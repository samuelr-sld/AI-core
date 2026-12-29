# Contracts between app processes

Use this when code in one process sends messages to another: an Electron window and its main process, a worker, or a child process.

## Rules

1. **One typed contract file.** List every channel with its request, response and error type. Both sides import it.
2. **Narrow channels.** `project:open` and `task:start`, never a generic `invoke(anything)` or `run-command`.
3. **Validate on arrival.** The receiving process checks the shape and the sender. A window is untrusted input, even in your own app.
4. **The privileged side decides.** Paths, permissions and commands are resolved in the main process. A window sends an id, not a file path or a command line.
5. **One error shape.** Return `{ ok: true, data }` or `{ ok: false, error: { code, message } }`. Do not let raw exceptions or stack traces cross.
6. **Streams have a lifecycle.** Long-running output needs a start, data, end and cancel message, all carrying the same id.
7. **Plan for a missing receiver.** A window can close and a child process can crash. Every request needs a timeout or a cancel path.

## Example

```typescript
// shared/contract.ts
type Result<T> = { ok: true; data: T } | { ok: false; error: { code: string; message: string } };

export interface Channels {
  'project:open': { request: { projectId: string }; response: Result<Project> };
  'task:start': { request: { taskId: string }; response: Result<{ runId: string }> };
  'task:cancel': { request: { runId: string }; response: Result<null> };
}
```

## Checks

- [ ] Every channel is in the contract file, with request, response and error types
- [ ] The receiver validates the payload and the sender
- [ ] No channel accepts a raw path, command or script
- [ ] Closing a window or killing a child process leaves no request waiting forever
