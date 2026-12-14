//! insideFM-local-zh — ASI host that runs the subtitle overlay together with GTA VI under VODKA.
//!
//! VODKA loads `.asi`/`.dll` files from `vodka-win64\mods` before the game starts. The subtitle
//! overlay is a separate Python application (it captures system loopback audio and paints its own
//! layered windows), so this DLL only supervises it:
//!
//!   * on load it reads `insidefm.ini` beside the DLL and, if `enabled` is on, starts
//!     `<payload>\runtime\pythonw.exe <payload>\insideFM.py`;
//!   * the child is put in a Job Object with `KILL_ON_JOB_CLOSE`. When the game process exits —
//!     normally or by crash — the job handle closes and Windows kills the whole overlay tree
//!     (pythonw + the recognition worker), with no work needed in the loader-locked detach path.
//!
//! Nothing in the game's memory is touched: no hooks, no patches. The child runs with
//! CREATE_NO_WINDOW so the game keeps focus. Logs go to `insidefm-asi.log` beside the DLL.
//!
//! MIT licence. The overlay payload itself is a separate, MIT-licensed project (see README).

#![allow(non_snake_case)]

use std::ffi::OsString;
use std::fs::{File, OpenOptions};
use std::io::Write;
use std::os::windows::ffi::OsStringExt;
use std::os::windows::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Mutex, OnceLock};

use windows_sys::Win32::Foundation::{CloseHandle, HANDLE};
use windows_sys::Win32::System::JobObjects::{
    AssignProcessToJobObject, CreateJobObjectW, JobObjectExtendedLimitInformation,
    SetInformationJobObject, JOBOBJECT_EXTENDED_LIMIT_INFORMATION,
    JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE,
};
use windows_sys::Win32::System::LibraryLoader::{
    DisableThreadLibraryCalls, GetModuleFileNameW, GetModuleHandleW,
};
use windows_sys::Win32::System::SystemServices::DLL_PROCESS_ATTACH;
use windows_sys::Win32::System::Threading::{OpenProcess, PROCESS_SET_QUOTA, PROCESS_TERMINATE};

const VERSION: &str = "1.0.0";

/// Default payload folder under `mods\`, overridable with `subdir` in the ini.
const DEFAULT_SUBDIR: &str = "insideFM-local-zh";
const INI_NAME: &str = "insidefm.ini";
const LOG_NAME: &str = "insidefm-asi.log";

/// CREATE_NO_WINDOW: the child gets no console and never steals focus.
const CREATE_NO_WINDOW: u32 = 0x0800_0000;

static SELF_DIR: OnceLock<PathBuf> = OnceLock::new();
static LOG: OnceLock<Mutex<Option<File>>> = OnceLock::new();
static STARTED: AtomicBool = AtomicBool::new(false);

/// Raw HANDLE is a pointer; the job handle is only ever created on the loader thread and kept
/// open for the process lifetime, so wrapping it for Send/Sync is sound here.
struct JobHandle(HANDLE);
unsafe impl Send for JobHandle {}
unsafe impl Sync for JobHandle {}
static JOB: OnceLock<JobHandle> = OnceLock::new();

fn log_line(msg: &str) {
    let cell = LOG.get_or_init(|| Mutex::new(None));
    let mut guard = match cell.lock() {
        Ok(g) => g,
        Err(p) => p.into_inner(),
    };
    if guard.is_none() {
        let dir = SELF_DIR.get().cloned().unwrap_or_else(|| PathBuf::from("."));
        let path = dir.join(LOG_NAME);
        *guard = OpenOptions::new().create(true).append(true).open(path).ok();
    }
    if let Some(f) = guard.as_mut() {
        let _ = writeln!(f, "[{}] {}", std::process::id(), msg);
        let _ = f.flush();
    }
}

/// Read the DLL's own directory from its module handle, so the ini and payload resolve next to
/// `vodka-win64\mods` regardless of which host process loaded us.
fn module_dir(hinst: *mut core::ffi::c_void) -> PathBuf {
    let mut buf = [0u16; 1024];
    let mut n = unsafe { GetModuleFileNameW(hinst, buf.as_mut_ptr(), buf.len() as u32) } as usize;
    if n == 0 {
        let h = unsafe { GetModuleHandleW(std::ptr::null()) };
        n = unsafe { GetModuleFileNameW(h, buf.as_mut_ptr(), buf.len() as u32) } as usize;
        if n == 0 {
            return PathBuf::from(".");
        }
    }
    let p = PathBuf::from(OsString::from_wide(&buf[..n]));
    p.parent()
        .map(Path::to_path_buf)
        .unwrap_or_else(|| PathBuf::from("."))
}

/// Minimal key=value ini reader: sections are flattened, `;`/`#` start comments.
fn read_ini(path: &Path) -> Vec<(String, String)> {
    let mut out = Vec::new();
    let text = match std::fs::read_to_string(path) {
        Ok(t) => t,
        Err(_) => return out,
    };
    for raw in text.lines() {
        let line = raw.trim();
        if line.is_empty()
            || line.starts_with(';')
            || line.starts_with('#')
            || line.starts_with('[')
        {
            continue;
        }
        if let Some((k, v)) = line.split_once('=') {
            out.push((k.trim().to_ascii_lowercase(), v.trim().to_string()));
        }
    }
    out
}

fn get<'a>(pairs: &'a [(String, String)], key: &str) -> Option<&'a str> {
    pairs.iter().find(|(k, _)| k == key).map(|(_, v)| v.as_str())
}

fn truthy(v: Option<&str>, default: bool) -> bool {
    match v.map(|s| s.trim().to_ascii_lowercase()) {
        None => default,
        Some(s) => matches!(s.as_str(), "1" | "on" | "true" | "yes"),
    }
}

fn find_pythonw(dir: &Path) -> PathBuf {
    let bundled = dir.join("runtime").join("pythonw.exe");
    if bundled.is_file() {
        return bundled;
    }
    let bundled_py = dir.join("runtime").join("python.exe");
    if bundled_py.is_file() {
        return bundled_py;
    }
    PathBuf::from("pythonw.exe")
}

fn start_child(dir: &Path, pairs: &[(String, String)]) -> Option<std::process::Child> {
    let script = dir.join("insideFM.py");
    if !script.is_file() {
        log_line(&format!("payload missing: {}", script.display()));
        return None;
    }
    let py = find_pythonw(dir);
    log_line(&format!("starting {} {}", py.display(), script.display()));
    let mut cmd = Command::new(&py);
    cmd.arg(&script)
        .current_dir(dir)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .creation_flags(CREATE_NO_WINDOW);
    // Match the launcher's environment hygiene: don't inherit a foreign PYTHONHOME.
    cmd.env_remove("PYTHONHOME");
    cmd.env_remove("PYTHONPATH");
    cmd.env_remove("PYTHONSTARTUP");
    if let Some(extra) = get(pairs, "args") {
        for a in extra.split_whitespace() {
            cmd.arg(a);
        }
    }
    cmd.spawn().ok()
}

/// Create a job that kills its members when the last handle closes, and put `pid` in it. We keep
/// the job handle alive for the life of the DLL, so when the game process dies the handle is
/// released by the OS and the whole overlay tree is terminated automatically.
fn put_in_kill_job(pid: u32) {
    let job = unsafe { CreateJobObjectW(std::ptr::null(), std::ptr::null()) };
    if job.is_null() {
        log_line("CreateJobObjectW failed");
        return;
    }
    let mut info: JOBOBJECT_EXTENDED_LIMIT_INFORMATION = unsafe { std::mem::zeroed() };
    info.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
    let ok = unsafe {
        SetInformationJobObject(
            job,
            JobObjectExtendedLimitInformation,
            &info as *const _ as *const core::ffi::c_void,
            std::mem::size_of::<JOBOBJECT_EXTENDED_LIMIT_INFORMATION>() as u32,
        )
    };
    if ok == 0 {
        log_line("SetInformationJobObject(KILL_ON_JOB_CLOSE) failed");
    }
    let hproc = unsafe { OpenProcess(PROCESS_SET_QUOTA | PROCESS_TERMINATE, 0, pid) };
    if hproc.is_null() {
        log_line("OpenProcess(child) failed");
        unsafe { CloseHandle(job) };
        return;
    }
    let assigned = unsafe { AssignProcessToJobObject(job, hproc) };
    unsafe { CloseHandle(hproc) };
    if assigned == 0 {
        log_line("AssignProcessToJobObject failed");
        unsafe { CloseHandle(job) };
        return;
    }
    // Keep the handle open; it is closed implicitly when the host process exits.
    let _ = JOB.set(JobHandle(job));
    log_line(&format!("child pid {pid} assigned to kill-on-close job"));
}

unsafe extern "system" fn dll_main(
    hinst: *mut core::ffi::c_void,
    reason: u32,
    _reserved: *mut core::ffi::c_void,
) -> i32 {
    if reason == DLL_PROCESS_ATTACH {
        DisableThreadLibraryCalls(hinst);
        let dir = module_dir(hinst);
        let _ = SELF_DIR.set(dir.clone());
        log_line(&format!("insideFM-asi {VERSION} loaded from {}", dir.display()));

        let pairs = read_ini(&dir.join(INI_NAME));
        if !truthy(get(&pairs, "enabled"), true) {
            log_line("enabled=0 in insidefm.ini; not starting the overlay");
            return 1;
        }
        if STARTED.swap(true, Ordering::SeqCst) {
            return 1;
        }
        let sub = get(&pairs, "subdir").unwrap_or(DEFAULT_SUBDIR);
        let payload = if sub.is_empty() {
            dir.clone()
        } else {
            dir.join(sub)
        };
        log_line(&format!("payload dir {}", payload.display()));
        match start_child(&payload, &pairs) {
            Some(c) => {
                let pid = c.id();
                log_line(&format!("overlay started, pid {pid}"));
                put_in_kill_job(pid);
                // Detach the Child so it is never waited on; the job owns its lifetime now.
                drop(c);
            }
            None => log_line("overlay failed to start (see ini/payload)"),
        }
    }
    // DLL_PROCESS_DETACH needs no work: the kill-on-close job handle dies with this process.
    1
}

// Export both the ASI entry point and DllMain so VODKA/ASI loaders accept it either way.
#[no_mangle]
pub extern "system" fn InitializeASI() -> u32 {
    log_line("InitializeASI called");
    0
}

#[no_mangle]
pub unsafe extern "system" fn DllMain(
    hinst: *mut core::ffi::c_void,
    reason: u32,
    reserved: *mut core::ffi::c_void,
) -> i32 {
    dll_main(hinst, reason, reserved)
}
