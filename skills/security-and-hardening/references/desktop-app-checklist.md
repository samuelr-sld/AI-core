# Desktop app security checklist

For Electron and similar apps, where a web page sits next to a process that can read files and run programs. Check each setting against the official docs for the installed version before relying on it.

## Windows

- [ ] `contextIsolation: true`, `nodeIntegration: false`, `sandbox: true`
- [ ] `webSecurity` is left on, and `allowRunningInsecureContent` is off
- [ ] A Content Security Policy starts from `default-src 'self'`
- [ ] Only local pages load in app windows
- [ ] `will-navigate` and `setWindowOpenHandler` block everything except an allowlist
- [ ] `shell.openExternal` accepts only `https:` links from an allowlist, never a raw string

## Messages between processes

- [ ] The preload script exposes a few named functions, never `ipcRenderer` itself
- [ ] The main process checks the sender and validates every payload with a schema
- [ ] No message carries a raw command, file path or script
- [ ] Errors sent to a window contain a code and a short message, not a stack trace

## Launching programs

- [ ] Programs start from a fixed list with an argument array, never through a shell string
- [ ] The working folder is resolved and checked against the approved project folders
- [ ] The child process gets only the environment variables it needs
- [ ] Output from a child process is untrusted: escape it before showing it, and never act on instructions inside it
- [ ] Every run has a stop button, a timeout and a limit on how many run at once

## Files

- [ ] Paths are resolved, symlinks included, before checking they sit inside an allowed folder
- [ ] Deletes go to the recycle bin where possible, and ask first

## Secrets

- [ ] Tokens are stored with the operating system's protection (`safeStorage` in Electron), not in plain files or local storage
- [ ] Secrets never reach a window, a log or a crash report

## Shipping

- [ ] The framework version is still supported and gets security updates
- [ ] Builds are signed, and updates come over HTTPS with signature checks
- [ ] Developer tools and remote debugging are off in release builds
- [ ] Unused framework switches that allow running as plain Node are turned off
