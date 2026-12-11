#!/usr/bin/env node
import { spawn } from 'node:child_process';
import { mkdirSync, readFileSync, renameSync, unlinkSync, writeFileSync } from 'node:fs';
import { readFile } from 'node:fs/promises';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import readline from 'node:readline';

const HERE = dirname(fileURLToPath(import.meta.url));
const PS1 = join(HERE, 'desktop.ps1');

// Disk-backed task queue. It lives next to the server so tasks survive a
// restart of OpenCode and stay out of the chat history.
const STORE_DIR = join(process.env.APPDATA || process.env.TEMP || '.', 'opencode', 'windows-desktop');
const STORE_PATH = join(STORE_DIR, 'tasks.json');
const CLAIM_PATH = join(STORE_DIR, 'runner.claim');
const CANCELLED_LIMIT = 200;
const TASK_STATUSES = ['pending', 'active', 'done', 'blocked'];

class ToolError extends Error {}

function emptyStore() {
    return { tasks: [], cancelledIds: [], nextId: 1 };
}

function loadStore() {
    try {
        const parsed = JSON.parse(readFileSync(STORE_PATH, 'utf8'));
        const tasks = Array.isArray(parsed?.tasks) ? parsed.tasks.filter((task) => task && typeof task.id === 'string') : [];
        const cancelledIds = Array.isArray(parsed?.cancelledIds) ? parsed.cancelledIds.filter((id) => typeof id === 'string') : [];
        const nextId = Number.isInteger(parsed?.nextId) && parsed.nextId > 0 ? parsed.nextId : 1;
        return { tasks, cancelledIds, nextId };
    } catch {
        return emptyStore();
    }
}

function saveStore(store) {
    mkdirSync(STORE_DIR, { recursive: true });
    const temp = `${STORE_PATH}.${process.pid}.tmp`;
    writeFileSync(temp, `${JSON.stringify(store, null, 2)}\n`);
    renameSync(temp, STORE_PATH);
}

function taskCounts(store) {
    const counts = { total: store.tasks.length, pending: 0, active: 0, done: 0, blocked: 0, cancelled: store.cancelledIds.length };
    for (const task of store.tasks) {
        if (counts[task.status] !== undefined) counts[task.status] += 1;
    }
    return counts;
}

const KNOWN_STATUS = new Set(TASK_STATUSES);

function requiredId(args = {}) {
    const id = typeof args.id === 'string' ? args.id.trim() : '';
    if (!id) throw new ToolError('id is required. Call list_tasks to see task ids.');
    return id;
}

function addTask(args = {}) {
    const text = typeof args.text === 'string' ? args.text.trim() : '';
    if (!text) throw new ToolError('text is required.');
    const status = args.status ? String(args.status) : 'pending';
    if (!KNOWN_STATUS.has(status)) throw new ToolError(`Unknown status '${status}'. Use pending, active, done, or blocked.`);
    const run = normalizeRun(args.run);
    const store = loadStore();
    const requestedId = typeof args.id === 'string' && args.id.trim() ? args.id.trim() : null;
    const id = requestedId || `task-${store.nextId}`;
    if (store.cancelledIds.includes(id)) {
        throw new ToolError(`Task '${id}' was cancelled. A cancelled task is dropped for good; add a new task instead of re-queueing it.`);
    }
    if (store.tasks.some((task) => task.id === id)) throw new ToolError(`Task '${id}' already exists. Use update_task to change it.`);
    const now = new Date().toISOString();
    const task = {
        id,
        text,
        status,
        priority: args.priority === undefined ? 0 : Number(args.priority) || 0,
        notes: args.notes === undefined ? null : String(args.notes),
        dueAt: args.dueAt === undefined ? null : String(args.dueAt),
        run,
        idleMs: args.idleMs === undefined ? null : Math.max(0, Number(args.idleMs) || 0),
        restoreFocus: args.restoreFocus === false ? false : true,
        maxAttempts: args.maxAttempts === undefined ? null : Math.max(1, Number(args.maxAttempts) || 1),
        attempts: 0,
        deferredCount: 0,
        nextEligibleAt: null,
        lastError: null,
        result: null,
        createdAt: now,
        updatedAt: now,
    };
    store.tasks.push(task);
    if (!requestedId) store.nextId += 1;
    saveStore(store);
    return { added: true, task, counts: taskCounts(store), storePath: STORE_PATH };
}

function listTasks(args = {}) {
    const store = loadStore();
    const status = args.status ? String(args.status) : null;
    if (status && !KNOWN_STATUS.has(status)) throw new ToolError(`Unknown status '${status}'. Use pending, active, done, or blocked.`);
    const includeCancelled = Boolean(args.includeCancelled);
    let tasks = store.tasks;
    if (status) tasks = tasks.filter((task) => task.status === status);
    else if (!includeCancelled) tasks = tasks.filter((task) => task.status !== 'cancelled');
    return { count: tasks.length, tasks, cancelledIds: includeCancelled ? store.cancelledIds : undefined, counts: taskCounts(store), storePath: STORE_PATH };
}

function updateTask(args = {}) {
    const id = requiredId(args);
    const store = loadStore();
    if (store.cancelledIds.includes(id)) {
        throw new ToolError(`Task '${id}' was cancelled and is gone. Do not retry it; add a new task if the work is still wanted.`);
    }
    const task = store.tasks.find((entry) => entry.id === id);
    if (!task) throw new ToolError(`No task with id '${id}'. Call list_tasks to see task ids.`);
    if (args.text !== undefined) task.text = String(args.text);
    if (args.status !== undefined) {
        const status = String(args.status);
        if (!KNOWN_STATUS.has(status)) throw new ToolError(`Unknown status '${status}'. Use pending, active, done, or blocked.`);
        task.status = status;
    }
    if (args.notes !== undefined) task.notes = args.notes === null ? null : String(args.notes);
    if (args.priority !== undefined) task.priority = Number(args.priority) || 0;
    if (args.dueAt !== undefined) task.dueAt = args.dueAt === null ? null : String(args.dueAt);
    task.updatedAt = new Date().toISOString();
    saveStore(store);
    return { updated: true, task, counts: taskCounts(store) };
}

function cancelTask(args = {}) {
    const id = requiredId(args);
    const store = loadStore();
    if (store.cancelledIds.includes(id)) {
        return { cancelled: true, alreadyCancelled: true, dropped: true, id, remaining: store.tasks.length, counts: taskCounts(store) };
    }
    const index = store.tasks.findIndex((entry) => entry.id === id);
    if (index < 0) throw new ToolError(`No task with id '${id}'. Call list_tasks to see task ids.`);
    let killed = false;
    if (RUNNER.current && RUNNER.current.id === id && RUNNER.current.child) {
        try { RUNNER.current.child.kill(); killed = true; } catch { }
    }
    const [removed] = store.tasks.splice(index, 1);
    store.cancelledIds.push(id);
    if (store.cancelledIds.length > CANCELLED_LIMIT) store.cancelledIds = store.cancelledIds.slice(-CANCELLED_LIMIT);
    saveStore(store);
    return {
        cancelled: true,
        dropped: true,
        neverRetry: true,
        id,
        stoppedRunning: killed,
        removed: { ...removed, status: 'cancelled', cancelledAt: new Date().toISOString(), reason: args.reason === undefined ? null : String(args.reason) },
        remaining: store.tasks.length,
        counts: taskCounts(store),
    };
}

function purgeCancelledTasks() {
    const store = loadStore();
    const before = store.tasks.length;
    store.tasks = store.tasks.filter((task) => task.status !== 'cancelled');
    const cleared = store.cancelledIds.length;
    store.cancelledIds = [];
    saveStore(store);
    return { purged: before - store.tasks.length, clearedTombstones: cleared, remaining: store.tasks.length, counts: taskCounts(store) };
}

// --- Proactive task runner ---------------------------------------------------
// A pending task that carries a `run` payload is picked up by a timer, but only
// while the user is idle. The batch runs with the guard on, so a return to the
// keyboard aborts it and the task goes back to pending instead of failing.
// Quota and backoff keep the loop from spinning or burning calls.

const RUNNER = {
    enabled: true,
    intervalMs: 5000,
    minGapMs: 10000,
    maxRunsPerHour: 30,
    idleDefaultMs: 60000,
    maxAttemptsDefault: 3,
    skipCooldownMs: 15000,
    runs: [],
    ticks: 0,
    lastTickAt: null,
    lastRunAt: null,
    lastSkip: null,
    nextCheckAt: 0,
    current: null,
};

function normalizeRun(run) {
    if (run === undefined || run === null) return null;
    if (typeof run !== 'object' || Array.isArray(run)) throw new ToolError('run must be an object with steps or action.');
    const steps = Array.isArray(run.steps) ? run.steps : null;
    const action = typeof run.action === 'string' ? run.action.trim() : '';
    if ((!steps || steps.length === 0) && !action) {
        throw new ToolError('run needs steps (a run_action_batch list) or action (launch_and_inspect).');
    }
    if (action && action !== 'launch_and_inspect' && action !== 'run_action_batch') {
        throw new ToolError("run.action must be 'launch_and_inspect' or 'run_action_batch'.");
    }
    if (steps && steps.length > 200) throw new ToolError('run.steps has more than 200 steps.');
    const payload = run.payload && typeof run.payload === 'object' && !Array.isArray(run.payload) ? run.payload : {};
    return { action: action || 'run_action_batch', steps, payload };
}

function quotaState(now = Date.now()) {
    RUNNER.runs = RUNNER.runs.filter((at) => now - at < 3600000);
    const sinceLastRunMs = RUNNER.lastRunAt === null ? null : now - RUNNER.lastRunAt;
    return {
        runsLastHour: RUNNER.runs.length,
        maxRunsPerHour: RUNNER.maxRunsPerHour,
        minGapMs: RUNNER.minGapMs,
        sinceLastRunMs,
        exhausted: RUNNER.runs.length >= RUNNER.maxRunsPerHour,
        gapBlocked: sinceLastRunMs !== null && sinceLastRunMs < RUNNER.minGapMs,
    };
}

function dueCandidates(store, now = Date.now(), ignoreSchedule = false) {
    return store.tasks
        .filter((task) => task.status === 'pending' && task.run)
        .filter((task) => (Array.isArray(task.run.steps) ? task.run.steps.length > 0 : Boolean(task.run.action)))
        .filter((task) => ignoreSchedule || !task.dueAt || Date.parse(task.dueAt) <= now)
        .filter((task) => ignoreSchedule || !task.nextEligibleAt || Date.parse(task.nextEligibleAt) <= now)
        .sort((a, b) => (b.priority || 0) - (a.priority || 0) || String(a.createdAt).localeCompare(String(b.createdAt)));
}

// Two server instances (two OpenCode sessions) share one store, so a run is
// claimed on disk first: the second instance skips a task that is taken.
function tryClaim(id) {
    const now = Date.now();
    let held = null;
    try { held = JSON.parse(readFileSync(CLAIM_PATH, 'utf8')); } catch { }
    if (held && held.until > now) return false;
    try {
        writeFileSync(CLAIM_PATH, JSON.stringify({ pid: process.pid, id, until: now + 120000 }));
    } catch {
        return false;
    }
    try {
        const after = JSON.parse(readFileSync(CLAIM_PATH, 'utf8'));
        return after.pid === process.pid && after.id === id;
    } catch {
        return false;
    }
}

function releaseClaim() {
    try {
        const held = JSON.parse(readFileSync(CLAIM_PATH, 'utf8'));
        if (held.pid === process.pid) unlinkSync(CLAIM_PATH);
    } catch { }
}

function finishRun() {
    RUNNER.runs.push(Date.now());
    RUNNER.lastRunAt = Date.now();
}

async function executeTask(task, options = {}) {
    const store = loadStore();
    if (store.cancelledIds.includes(task.id)) return { id: task.id, skipped: 'cancelled' };
    const live = store.tasks.find((entry) => entry.id === task.id);
    if (!live) return { id: task.id, skipped: 'gone' };

    const idleMs = Number.isFinite(live.idleMs) ? live.idleMs : RUNNER.idleDefaultMs;
    let previousFocus = null;
    if (!options.force) {
        const activity = await serial(() => callPowerShellWarm('activity', {}, 30000));
        previousFocus = activity.foreground ?? null;
        if (activity.idleMs < idleMs) {
            RUNNER.lastSkip = {
                at: new Date().toISOString(),
                id: live.id,
                reason: 'user-active',
                idleMs: activity.idleMs,
                neededMs: idleMs,
                foreground: activity.foreground?.process ?? null,
            };
            RUNNER.nextCheckAt = Date.now() + RUNNER.skipCooldownMs;
            return { id: live.id, skipped: 'user-active', idleMs: activity.idleMs, neededMs: idleMs, foreground: activity.foreground?.process ?? null };
        }
    } else if (live.restoreFocus !== false) {
        try {
            const activity = await serial(() => callPowerShellWarm('activity', {}, 30000));
            previousFocus = activity.foreground ?? null;
        } catch { }
    }

    if (!tryClaim(live.id)) {
        return { id: live.id, skipped: 'claimed-by-other-runner' };
    }

    live.status = 'active';
    live.attempts = (live.attempts || 0) + 1;
    live.lastAttemptAt = new Date().toISOString();
    live.updatedAt = live.lastAttemptAt;
    saveStore(store);

    const startedAt = Date.now();
    RUNNER.current = { id: live.id, startedAt, child: null };
    const isLaunch = live.run.action === 'launch_and_inspect';
    // A forced run is the user saying "now": the guard would abort it at once,
    // so it only guards a run that waits for idle on its own.
    const guard = !options.force;
    const payload = isLaunch
        ? { ...live.run.payload, guard }
        : { ...live.run.payload, steps: live.run.steps, guard, screenshot: false, yieldMs: 0 };

    // A cancel from another server process cannot reach RUNNER.current, so the
    // store is watched too: a tombstone kills the running child within a second.
    const cancelWatch = setInterval(() => {
        try {
            if (loadStore().cancelledIds.includes(live.id) && RUNNER.current && RUNNER.current.child) {
                try { RUNNER.current.child.kill(); } catch { }
            }
        } catch { }
    }, 1000);
    if (typeof cancelWatch.unref === 'function') cancelWatch.unref();

    try {
        const result = await serial(() => callPowerShellWarm(isLaunch ? 'launch_and_inspect' : 'run_action_batch', payload, 600000, (child) => {
            if (RUNNER.current) RUNNER.current.child = child;
        }));
        const after = loadStore();
        if (after.cancelledIds.includes(live.id)) {
            finishRun();
            return { id: live.id, cancelled: true, elapsedMs: Date.now() - startedAt };
        }
        // A batch that ok-reports an interruption or a failed step is not a
        // success: send it through the failure path so it defers or retries.
        if (result.interrupted_by_user === true) {
            const stop = new Error('The user came back during the run, so the batch stopped.');
            stop.details = { interrupted_by_user: true, interrupt: result.interrupt ?? null };
            throw stop;
        }
        if (result.completed === false) {
            const stop = new Error(String(result.error || 'The batch did not complete.'));
            stop.details = { stage: 'batch', failedStep: result.failedStep ?? null, executed: result.executed ?? null };
            throw stop;
        }
        const target = after.tasks.find((entry) => entry.id === live.id);
        if (target) {
            target.status = 'done';
            target.result = {
                at: new Date().toISOString(),
                elapsedMs: Date.now() - startedAt,
                steps: Array.isArray(result.steps) ? result.steps.length : null,
                screenshot: result.screenshot?.path ?? null,
            };
            target.lastError = null;
            target.nextEligibleAt = null;
            target.updatedAt = new Date().toISOString();
            saveStore(after);
        }
        // Give the user their window back: the run may have focused another app.
        let focusRestored = false;
        if (live.restoreFocus !== false && previousFocus && previousFocus.hwnd) {
            try {
                const nowForeground = await serial(() => callPowerShellWarm('activity', {}, 30000));
                if (nowForeground.foreground && nowForeground.foreground.hwnd !== previousFocus.hwnd) {
                    await serial(() => callPowerShellWarm('focus_window', { window: `hwnd:${previousFocus.hwnd}` }, 30000));
                    focusRestored = true;
                }
            } catch { }
        }
        finishRun();
        return { id: live.id, done: true, elapsedMs: Date.now() - startedAt, steps: Array.isArray(result.steps) ? result.steps.length : null, focusRestored, forced: Boolean(options.force) };
    } catch (error) {
        const details = error?.details;
        const interrupted = details?.interrupted_by_user === true;
        const after = loadStore();
        if (after.cancelledIds.includes(live.id)) {
            finishRun();
            return { id: live.id, cancelled: true, elapsedMs: Date.now() - startedAt };
        }
        const target = after.tasks.find((entry) => entry.id === live.id);
        const attempts = target?.attempts ?? live.attempts;
        const maxAttempts = Number.isFinite(target?.maxAttempts) ? target.maxAttempts : RUNNER.maxAttemptsDefault;
        let status = 'pending';
        if (target) {
            target.lastError = String(error?.message || error).slice(0, 500);
            target.updatedAt = new Date().toISOString();
            if (interrupted) {
                target.status = 'pending';
                target.deferredCount = (target.deferredCount || 0) + 1;
                target.attempts = Math.max(0, attempts - 1);
                target.nextEligibleAt = new Date(Date.now() + 60000).toISOString();
            } else if (attempts >= maxAttempts) {
                status = 'blocked';
                target.status = 'blocked';
                target.nextEligibleAt = null;
            } else {
                target.status = 'pending';
                target.nextEligibleAt = new Date(Date.now() + 30000 * attempts).toISOString();
            }
            saveStore(after);
        }
        finishRun();
        return { id: live.id, failed: true, interrupted, attempts, status, error: target?.lastError ?? String(error?.message || error) };
    } finally {
        clearInterval(cancelWatch);
        releaseClaim();
        RUNNER.current = null;
    }
}

async function tickRunner(options = {}) {
    if (RUNNER.current) {
        return { busy: true, current: { id: RUNNER.current.id, elapsedMs: Date.now() - RUNNER.current.startedAt } };
    }
    RUNNER.ticks += 1;
    RUNNER.lastTickAt = new Date().toISOString();
    const now = Date.now();
    if (!options.force && now < RUNNER.nextCheckAt) {
        return { ran: null, reason: 'cooldown', nextCheckInMs: RUNNER.nextCheckAt - now };
    }
    const store = loadStore();
    const candidates = dueCandidates(store, now, Boolean(options.force));
    if (candidates.length === 0) return { ran: null, pending: 0, reason: 'no-due-task' };
    const quota = quotaState(now);
    if (!options.force && (quota.exhausted || quota.gapBlocked)) {
        const reason = quota.exhausted ? 'hourly-quota' : 'min-gap';
        RUNNER.lastSkip = { at: new Date().toISOString(), id: candidates[0].id, reason, quota };
        return { ran: null, pending: candidates.length, reason, quota };
    }
    const outcome = await executeTask(candidates[0], { force: Boolean(options.force) });
    return { ran: outcome, pending: candidates.length - 1, quota: quotaState() };
}

function runnerState() {
    const store = loadStore();
    const now = Date.now();
    return {
        enabled: RUNNER.enabled,
        intervalMs: RUNNER.intervalMs,
        ticks: RUNNER.ticks,
        lastTickAt: RUNNER.lastTickAt,
        current: RUNNER.current ? { id: RUNNER.current.id, elapsedMs: now - RUNNER.current.startedAt } : null,
        lastSkip: RUNNER.lastSkip,
        quota: quotaState(now),
        dueNow: dueCandidates(store, now).map((task) => task.id),
        pendingWithRun: store.tasks.filter((task) => task.status === 'pending' && task.run).length,
        idleDefaultMs: RUNNER.idleDefaultMs,
        maxAttemptsDefault: RUNNER.maxAttemptsDefault,
        worker: workerState(),
        storePath: STORE_PATH,
    };
}

const taskTools = {
    add_task: addTask,
    list_tasks: listTasks,
    update_task: updateTask,
    cancel_task: cancelTask,
    purge_cancelled_tasks: purgeCancelledTasks,
    run_due_tasks: (args = {}) => tickRunner(args),
    get_task_runner_state: () => runnerState(),
};
const POWERSHELL = join(process.env.SystemRoot || 'C:\\Windows', 'System32', 'WindowsPowerShell', 'v1.0', 'powershell.exe');

function callPowerShell(action, payload, timeoutMs, onChild) {
    return new Promise((resolve, reject) => {
        const child = spawn(POWERSHELL, [
            '-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass',
            '-File', PS1, '-Action', action,
        ], { windowsHide: true, stdio: ['pipe', 'pipe', 'pipe'] });
        if (typeof onChild === 'function') { try { onChild(child); } catch { } }

        let stdout = '';
        let stderr = '';
        let settled = false;
        const timer = setTimeout(() => {
            if (settled) return;
            settled = true;
            child.kill();
            reject(new Error(`PowerShell action '${action}' timed out after ${timeoutMs}ms`));
        }, timeoutMs);

        child.stdout.setEncoding('utf8');
        child.stderr.setEncoding('utf8');
        child.stdout.on('data', (chunk) => { stdout += chunk; });
        child.stderr.on('data', (chunk) => { stderr += chunk; });
        child.on('error', (error) => {
            if (settled) return;
            settled = true;
            clearTimeout(timer);
            reject(error);
        });
        child.on('close', (code) => {
            if (settled) return;
            settled = true;
            clearTimeout(timer);
            const text = stdout.trim();
            let parsed;
            try {
                parsed = JSON.parse(text);
            } catch {
                reject(new Error(
                    `PowerShell action '${action}' returned invalid JSON (exit ${code}). ` +
                    `stdout: ${text.slice(0, 1500) || '(empty)'} stderr: ${stderr.slice(0, 1500) || '(empty)'}`,
                ));
                return;
            }
            if (!parsed || parsed.ok === false) {
                const error = new Error(parsed?.error || `PowerShell action '${action}' failed (exit ${code})`);
                if (parsed) error.details = parsed;
                reject(error);
                return;
            }
            resolve(parsed);
        });
        child.stdin.end(JSON.stringify(payload ?? {}));
    });
}

// --- Warm worker -------------------------------------------------------------
// One PowerShell process stays alive with the engine parsed, so a call costs
// milliseconds instead of the ~2 s cold start. A hung worker is killed after the
// call timeout, and a dead worker is rebuilt on the next call; the call that hit
// the dead worker is retried once the cold way.
const WORKER_MARK = '@@WD@@';

let worker = null;
let workerRestarts = 0;
let workerColdRetries = 0;

function spawnWorker() {
    const child = spawn(POWERSHELL, [
        '-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass',
        '-File', PS1, '-Worker',
    ], { windowsHide: true, stdio: ['pipe', 'pipe', 'pipe'] });
    const state = { child, buffer: '', stderr: '', pending: null, ready: false, calls: 0, startedAt: Date.now() };
    child.stdout.setEncoding('utf8');
    child.stderr.setEncoding('utf8');
    child.stdout.on('data', (chunk) => {
        state.buffer += chunk;
        let index;
        while ((index = state.buffer.indexOf(WORKER_MARK)) >= 0) {
            const start = index + WORKER_MARK.length;
            const end = state.buffer.indexOf('\n', start);
            if (end < 0) break;
            const text = state.buffer.slice(start, end).trim();
            state.buffer = state.buffer.slice(end + 1);
            if (!text) continue;
            let parsed;
            try { parsed = JSON.parse(text); } catch { continue; }
            if (parsed && parsed.ready === true) { state.ready = true; continue; }
            const pending = state.pending;
            state.pending = null;
            if (!pending) continue;
            state.calls += 1;
            if (parsed && parsed.ok === false) {
                const error = new Error(parsed.error || 'PowerShell action failed');
                error.details = parsed;
                pending.reject(error);
            } else {
                pending.resolve(parsed);
            }
        }
        if (state.buffer.length > 8 * 1024 * 1024) state.buffer = state.buffer.slice(-4096);
    });
    child.stderr.on('data', (chunk) => { state.stderr = `${state.stderr}${chunk}`.slice(-2000); });
    child.on('exit', (code) => {
        if (worker === state) worker = null;
        const pending = state.pending;
        state.pending = null;
        if (!pending) return;
        const error = new Error(`The PowerShell worker exited (code ${code}). ${state.stderr}`.replace(/\s+/g, ' ').trim());
        error.workerDied = true;
        pending.reject(error);
    });
    child.on('error', (spawnError) => {
        if (worker === state) worker = null;
        const pending = state.pending;
        state.pending = null;
        if (!pending) return;
        const error = new Error(`The PowerShell worker could not start: ${spawnError.message}`);
        error.workerDied = true;
        pending.reject(error);
    });
    return state;
}

function callWorkerOnce(action, payload, timeoutMs, onChild) {
    if (!worker) {
        worker = spawnWorker();
        workerRestarts += 1;
    }
    const state = worker;
    return new Promise((resolve, reject) => {
        const timer = setTimeout(() => {
            if (state.pending && state.pending.timer === timer) {
                state.pending = null;
                try { state.child.kill(); } catch { }
                if (worker === state) worker = null;
                const error = new Error(`PowerShell action '${action}' timed out after ${timeoutMs}ms`);
                error.workerDied = true;
                reject(error);
            }
        }, timeoutMs);
        state.pending = {
            timer,
            resolve: (value) => { clearTimeout(timer); resolve(value); },
            reject: (error) => { clearTimeout(timer); reject(error); },
        };
        if (typeof onChild === 'function') { try { onChild(state.child); } catch { } }
        try {
            state.child.stdin.write(`${JSON.stringify({ action, payload: payload ?? {} })}\n`);
        } catch (writeError) {
            state.pending = null;
            clearTimeout(timer);
            if (worker === state) worker = null;
            writeError.workerDied = true;
            reject(writeError);
        }
    });
}

// The first call pays the worker start and the script parse. A client takes a
// moment after initialize before it calls a tool, so the worker is warmed there
// and that one-time cost lands in the gap instead of in the first action.
let warmStarted = false;
function warmWorker() {
    if (warmStarted) return;
    warmStarted = true;
    serial(() => callPowerShellWarm('activity', {}, 30000)).catch(() => { });
}

async function callPowerShellWarm(action, payload, timeoutMs, onChild) {
    try {
        return await callWorkerOnce(action, payload, timeoutMs, onChild);
    } catch (error) {
        if (!error.workerDied) throw error;
        workerColdRetries += 1;
        return callPowerShell(action, payload, timeoutMs, onChild);
    }
}

function workerState() {
    return {
        running: Boolean(worker),
        ready: Boolean(worker?.ready),
        calls: worker?.calls ?? 0,
        uptimeMs: worker ? Date.now() - worker.startedAt : 0,
        restarts: workerRestarts,
        coldRetries: workerColdRetries,
    };
}

let chain = Promise.resolve();
function serial(task) {
    const run = chain.then(task, task);
    chain = run.then(() => undefined, () => undefined);
    return run;
}

const windowParam = {
    description: 'Window to target: an hwnd number, "hwnd:123", "pid:456", "process:notepad", "title:Some title", or a title substring. Defaults to the foreground window.',
};

const targetProperties = {
    window: windowParam,
    name: { type: 'string', description: 'Element name (visible text). Default match is case-insensitive contains.' },
    nameMatch: { type: 'string', enum: ['contains', 'exact', 'regex'], description: 'How to compare name. Defaults to contains.' },
    automationId: { type: 'string', description: 'UI Automation AutomationId, exact.' },
    className: { type: 'string', description: 'UI Automation ClassName, exact.' },
    controlType: { type: 'string', description: 'UI Automation control type, such as Button, Edit, Text, ListItem, MenuItem, TabItem, CheckBox, ComboBox, TreeItem, Window, Pane.' },
    index: { type: 'integer', minimum: 0, description: 'Which match to use when several elements match. Required when more than one matches.' },
};

const tools = [
    {
        name: 'windows_list_windows',
        description: 'List top-level windows with hwnd, title, process, pid, class name, bounds, visibility and minimized state. Hidden, cloaked (other virtual desktop), zero-size and untitled windows stay out unless includeInvisible is true. Call this first when a window target is ambiguous.',
        inputSchema: {
            type: 'object',
            properties: {
                includeInvisible: { type: 'boolean', description: 'Also include hidden windows and untitled windows. Default false.' },
                process: { type: 'string', description: 'Only windows of this process, for example notepad or notepad.exe.' },
            },
            additionalProperties: false,
        },
    },
    {
        name: 'windows_list_monitors',
        description: 'List monitors with physical desktop bounds, work area, device name, primary flag, DPI and scale factor. Use it to pick a monitor for windows_screenshot or a full-screen capture.',
        inputSchema: { type: 'object', properties: {}, additionalProperties: false },
    },
    {
        name: 'windows_screenshot',
        description: 'Capture the screen, one monitor or a window (optionally a region of it) to PNG and return the image plus metadata. A batch reply already carries the screen after its last step, so skip this call right after run_action_batch. Window captures restore and focus the window first, so they show what the user sees. Consecutive unchanged frames are flagged by frame.changed and frame.consecutiveUnchanged. Coordinates and pixels are physical screen pixels.',
        inputSchema: {
            type: 'object',
            properties: {
                window: windowParam,
                screen: { type: 'boolean', description: 'Capture the whole virtual desktop. Default false.' },
                monitor: { type: 'integer', minimum: 0, description: 'Capture only this monitor index (see windows_list_monitors).' },
                roi: {
                    type: 'object',
                    description: 'Crop inside the capture area (the window frame, the monitor, or the screen). Offsets are physical pixels from the top-left of that area and are clipped to it.',
                    properties: {
                        x: { type: 'integer' },
                        y: { type: 'integer' },
                        width: { type: 'integer', minimum: 1 },
                        height: { type: 'integer', minimum: 1 },
                    },
                    required: ['x', 'y', 'width', 'height'],
                    additionalProperties: false,
                },
                path: { type: 'string', description: 'Absolute PNG path. Defaults to a timestamped file under the temp folder.' },
                maxWidth: { type: 'integer', minimum: 0, description: 'Downscale captures wider than this. Default 1920; 0 keeps full resolution.' },
                delayMs: { type: 'integer', minimum: 0, maximum: 5000, description: 'Wait after focusing a window before capturing. Default 250.' },
            },
            additionalProperties: false,
        },
    },
    {
        name: 'windows_zoom',
        description: 'Capture one small region at native resolution and return it as an image: pass a window or the screen plus roi x, y, width and height in physical pixels from the top-left of that area. Use it to read small text, an icon, or a HUD value without downscaling a whole screen. maxWidth 0 (default) keeps the crop sharp. Same focusing and clipping rules as windows_screenshot.',
        inputSchema: {
            type: 'object',
            properties: {
                window: windowParam,
                screen: { type: 'boolean', description: 'Crop from the whole virtual desktop instead of a window. Default false.' },
                monitor: { type: 'integer', minimum: 0, description: 'Crop from this monitor index (see windows_list_monitors).' },
                roi: {
                    type: 'object',
                    description: 'The region to crop, in physical pixels from the top-left of the capture area.',
                    properties: {
                        x: { type: 'integer' },
                        y: { type: 'integer' },
                        width: { type: 'integer', minimum: 1 },
                        height: { type: 'integer', minimum: 1 },
                    },
                    required: ['x', 'y', 'width', 'height'],
                    additionalProperties: false,
                },
                maxWidth: { type: 'integer', minimum: 0, description: 'Only downscale above this width. 0 (default) keeps native resolution.' },
                path: { type: 'string', description: 'Absolute PNG path. Defaults to a timestamped file under the temp folder.' },
                delayMs: { type: 'integer', minimum: 0, maximum: 5000, description: 'Wait after focusing a window before capturing. Default 250.' },
            },
            required: ['roi'],
            additionalProperties: false,
        },
    },
    {
        name: 'run_powershell',
        description: "Run a PowerShell command in a hidden child process and return stdout, stderr, exitCode and durationMs. Use it for files and folders: list a directory, read or write a file, check a process, or any small script. It opens no console window and sends no input to the desktop, so it replaces a console launch plus a look at the screen. The child runs with -NoProfile -NonInteractive; pass workingDirectory to start elsewhere. A command that runs past timeoutMs (default 60000) is killed and reported with timedOut: true.",
        inputSchema: {
            type: 'object',
            properties: {
                command: { type: 'string', description: 'PowerShell script to run. Several lines are allowed.' },
                timeoutMs: { type: 'integer', minimum: 100, maximum: 600000, description: 'Kill the command after this many milliseconds. Default 60000.' },
                workingDirectory: { type: 'string', description: 'Folder to start in. Default is the current folder of the server.' },
                maxChars: { type: 'integer', minimum: 200, maximum: 200000, description: 'Cut each stream at this many characters. Default 40000.' },
            },
            required: ['command'],
            additionalProperties: false,
        },
    },
    {
        name: 'get_clipboard',
        description: 'Read the clipboard text directly, with chars and lines. Use it to check what a copy or cut put there instead of pasting into a window and looking at the screen.',
        inputSchema: { type: 'object', properties: {}, additionalProperties: false },
    },
    {
        name: 'set_clipboard',
        description: 'Put text on the clipboard and read it back, so the reply proves the write (verified: true). Paste it with windows_keys "CTRL+V", or with windows_key "CTRL+V".',
        inputSchema: {
            type: 'object',
            properties: { text: { type: 'string', description: 'Text to put on the clipboard. An empty string clears it.' } },
            required: ['text'],
            additionalProperties: false,
        },
    },
    {
        name: 'move_resize_window',
        description: 'Move and resize a window to exact physical pixels with SetWindowPos, restoring it first when it is maximized or minimized. No Snap Assist popup and no keyboard shortcut. Omitting x, y, width or height keeps the current value. It does not change focus unless focus is true.',
        inputSchema: {
            type: 'object',
            properties: {
                window: windowParam,
                x: { type: 'integer', description: 'Left edge in physical screen pixels.' },
                y: { type: 'integer', description: 'Top edge in physical screen pixels.' },
                width: { type: 'integer', minimum: 120, description: 'Outer window width in physical pixels.' },
                height: { type: 'integer', minimum: 80, description: 'Outer window height in physical pixels.' },
                focus: { type: 'boolean', description: 'Bring the window to the foreground after the move. Default false.' },
            },
            required: ['window'],
            additionalProperties: false,
        },
    },
    {
        name: 'windows_focus_window',
        description: 'Restore and bring a window to the foreground, then report whether it actually owns the foreground.',
        inputSchema: {
            type: 'object',
            properties: { window: windowParam },
            required: ['window'],
            additionalProperties: false,
        },
    },
    {
        name: 'windows_click',
        description: 'Click at absolute physical screen coordinates (or window-relative when window and space are given) with real SendInput: a human-like curved glide, then press and release. Pass smooth: false for a jump move.',
        inputSchema: {
            type: 'object',
            properties: {
                x: { type: 'integer', description: 'X coordinate in physical screen pixels, or inside the window when space is "window".' },
                y: { type: 'integer', description: 'Y coordinate in physical screen pixels, or inside the window when space is "window".' },
                button: { type: 'string', enum: ['left', 'right', 'middle'], description: 'Mouse button. Default left.' },
                double: { type: 'boolean', description: 'Double click. Default false.' },
                window: windowParam,
                space: { type: 'string', enum: ['screen', 'window'], description: 'Treat x and y as screen pixels (default) or window-relative pixels.' },
                focus: { type: 'boolean', description: 'Bring the window to the foreground first. Default true when window is given.' },
                smooth: { type: 'boolean', description: 'Glide the pointer along a human curve. Default true.' },
                durationMs: { type: 'integer', minimum: 0, maximum: 4000, description: 'Glide duration. 0 picks a distance-based default.' },
                curve: { type: 'number', minimum: 0, maximum: 1, description: 'Curve strength. Default 0.18.' },
                jitter: { type: 'number', minimum: 0, maximum: 1, description: 'Hand tremor amount. Default 0.2.' },
            },
            required: ['x', 'y'],
            additionalProperties: false,
        },
    },
    {
        name: 'windows_move_relative',
        description: 'Move the pointer by a relative delta with SendInput, for 3D viewports, games and camera look. Moves in small eased steps; the pointer stays put when the delta is 0.',
        inputSchema: {
            type: 'object',
            properties: {
                dx: { type: 'integer', description: 'Horizontal delta in pixels. Negative moves left.' },
                dy: { type: 'integer', description: 'Vertical delta in pixels. Negative moves up.' },
                durationMs: { type: 'integer', minimum: 0, maximum: 4000, description: 'Spread the delta over this time. 0 sends it in one move.' },
                jitter: { type: 'number', minimum: 0, maximum: 1, description: 'Wobble per step. Default 0.15.' },
                exact: { type: 'boolean', description: 'Finish with an absolute move so the pointer lands exactly where asked whenever the cursor is free. Default true. Set false for a game that reads raw input with a visible cursor.' },
            },
            required: ['dx', 'dy'],
            additionalProperties: false,
        },
    },
    {
        name: 'windows_drag',
        description: 'Drag from one point to another with SendInput: glide to the start, press, glide to the end, release. Use it for selections, sliders and drag-and-drop.',
        inputSchema: {
            type: 'object',
            properties: {
                x1: { type: 'integer', description: 'Start X in physical screen pixels, or window-relative with space: "window".' },
                y1: { type: 'integer', description: 'Start Y in physical screen pixels, or window-relative with space: "window".' },
                x2: { type: 'integer', description: 'End X.' },
                y2: { type: 'integer', description: 'End Y.' },
                button: { type: 'string', enum: ['left', 'right', 'middle'], description: 'Mouse button. Default left.' },
                durationMs: { type: 'integer', minimum: 100, maximum: 10000, description: 'Glide time from start to end. Default 600.' },
                window: windowParam,
                space: { type: 'string', enum: ['screen', 'window'], description: 'Treat the points as screen pixels (default) or window-relative pixels.' },
            },
            required: ['x1', 'y1', 'x2', 'y2'],
            additionalProperties: false,
        },
    },
    {
        name: 'windows_scroll',
        description: 'Scroll the wheel with SendInput. Optionally glide the pointer to x/y first so the scroll lands on the right control.',
        inputSchema: {
            type: 'object',
            properties: {
                amount: { type: 'integer', description: 'Wheel notches. Positive scrolls up or right, negative down or left.' },
                horizontal: { type: 'boolean', description: 'Scroll sideways. Default false.' },
                x: { type: 'integer', description: 'Optional pointer X before scrolling.' },
                y: { type: 'integer', description: 'Optional pointer Y before scrolling.' },
                window: windowParam,
                space: { type: 'string', enum: ['screen', 'window'], description: 'Treat x and y as screen pixels (default) or window-relative pixels.' },
            },
            required: ['amount'],
            additionalProperties: false,
        },
    },
    {
        name: 'windows_key',
        description: 'Send one key with a realistic press, hold, release or discrete down/up, all through SendInput. Use hold for game movement or a long key press.',
        inputSchema: {
            type: 'object',
            properties: {
                key: { type: 'string', description: 'Key name such as A, 5, ENTER, SPACE, LEFT, F5, SHIFT.' },
                keyAction: { type: 'string', enum: ['press', 'down', 'up', 'hold'], description: 'press (default), down, up, or hold.' },
                holdMs: { type: 'integer', minimum: 0, maximum: 60000, description: 'Hold time in milliseconds for press or hold. Default 35-80ms at random.' },
                window: windowParam,
            },
            required: ['key'],
            additionalProperties: false,
        },
    },
    {
        name: 'windows_type',
        description: 'Type Unicode text into the focused window. Optionally focuses a target window first. Newlines press Enter and tabs press Tab.',
        inputSchema: {
            type: 'object',
            properties: {
                text: { type: 'string', description: 'Text to type.' },
                intervalMs: { type: 'integer', minimum: 0, maximum: 2000, description: 'Fixed delay between keys. Omit for a human 26-72ms rhythm with longer pauses after punctuation.' },
                window: windowParam,
            },
            required: ['text'],
            additionalProperties: false,
        },
    },
    {
        name: 'windows_keys',
        description: 'Press key combinations such as "CTRL+S", "ALT+F4" or "CTRL+A, DELETE". Separate several combinations with commas. Optionally focuses a target window first.',
        inputSchema: {
            type: 'object',
            properties: {
                keys: { type: 'string', description: 'One or more key combinations, comma separated.' },
                holdMs: { type: 'integer', minimum: 0, maximum: 60000, description: 'How long each key is held. Omit for a human 35-80ms press.' },
                window: windowParam,
            },
            required: ['keys'],
            additionalProperties: false,
        },
    },
    {
        name: 'windows_ui_tree',
        description: 'Dump the UI Automation control tree of a window. Use it to discover names, automation ids, control types and bounds before ui_find, ui_click, ui_focus or ui_set_value.',
        inputSchema: {
            type: 'object',
            properties: {
                window: windowParam,
                maxDepth: { type: 'integer', minimum: 1, maximum: 30, description: 'Tree depth limit. Default 8.' },
                maxNodes: { type: 'integer', minimum: 1, maximum: 5000, description: 'Node limit. Default 400.' },
                includeOffscreen: { type: 'boolean', description: 'Include elements marked off screen. Default false.' },
                includePatterns: { type: 'boolean', description: 'List supported UI Automation patterns per node. Slower; default false.' },
            },
            additionalProperties: false,
        },
    },
    {
        name: 'windows_ui_find',
        description: 'Find UI Automation elements in a window by name, automation id, class name or control type. Returns indexes for use with ui_click and ui_set_value.',
        inputSchema: {
            type: 'object',
            properties: {
                ...targetProperties,
                index: undefined,
                maxResults: { type: 'integer', minimum: 1, maximum: 200, description: 'Maximum matches to return. Default 20.' },
            },
            additionalProperties: false,
        },
    },
    {
        name: 'windows_ui_click',
        description: 'Click a UI Automation element by name, automation id, class name or control type. Uses Invoke, Toggle, SelectionItem or ExpandCollapse patterns, falling back to a mouse click at the element center. If several elements match, pass index.',
        inputSchema: {
            type: 'object',
            properties: targetProperties,
            additionalProperties: false,
        },
    },
    {
        name: 'windows_ui_set_value',
        description: 'Set the value of an editable UI Automation element through ValuePattern. Fails if the element does not support ValuePattern or is read-only.',
        inputSchema: {
            type: 'object',
            properties: {
                ...targetProperties,
                value: { type: 'string', description: 'New value.' },
            },
            required: ['value'],
            additionalProperties: false,
        },
    },
    {
        name: 'windows_ui_focus',
        description: 'Give keyboard focus to a UI Automation element, so a following windows_type or windows_keys goes to it.',
        inputSchema: {
            type: 'object',
            properties: targetProperties,
            additionalProperties: false,
        },
    },
    {
        name: 'windows_ui_wait',
        description: 'Wait until an element matching name, automationId, className or controlType appears (or disappears) in a window, then return the matches. It polls UI Automation, takes no screenshot, and needs no round trip from you, so use it after a click or a key that opens a dialog, a menu or a panel. Returns waitedMs and the matches for a following ui_click.',
        inputSchema: {
            type: 'object',
            properties: {
                ...targetProperties,
                index: undefined,
                state: { type: 'string', enum: ['appear', 'disappear'], description: 'Wait for the element to appear (default) or to go away.' },
                timeoutMs: { type: 'integer', minimum: 100, maximum: 300000, description: 'Give up after this long. Default 15000.' },
                pollMs: { type: 'integer', minimum: 20, maximum: 2000, description: 'How often to look again. Default 100.' },
                includeOffscreen: { type: 'boolean', description: 'Count off-screen elements as present. Default true, because a window that is not in front marks its controls off screen and they still exist. Pass false to wait only for controls the user can see.' },
            },
            additionalProperties: false,
        },
    },
    {
        name: 'windows_ui_text',
        description: 'Read the visible text of a window through UI Automation as plain text: labels, document text, edit values, list and tree rows. No screenshot and no image tokens, so it is the cheapest way to read a quest, a log, a dialog or a status line. Honors maxChars and maxNodes and reports truncated.',
        inputSchema: {
            type: 'object',
            properties: {
                window: windowParam,
                maxChars: { type: 'integer', minimum: 100, maximum: 50000, description: 'Text limit. Default 4000.' },
                maxNodes: { type: 'integer', minimum: 100, maximum: 20000, description: 'Element scan limit. Default 4000.' },
                includeOffscreen: { type: 'boolean', description: 'Also read elements marked off screen. Default false.' },
            },
            additionalProperties: false,
        },
    },
    {
        name: 'windows_wait_for_window',
        description: 'Wait until a top-level window with a matching title and/or process appears, then return it. Use after launching an app whose main window appears late.',
        inputSchema: {
            type: 'object',
            properties: {
                title: { type: 'string', description: 'Title text to match.' },
                titleMatch: { type: 'string', enum: ['contains', 'exact', 'regex'], description: 'How to compare the title. Default contains.' },
                process: { type: 'string', description: 'Process name filter, for example notepad or notepad.exe.' },
                timeoutMs: { type: 'integer', minimum: 100, maximum: 300000, description: 'Timeout. Default 30000.' },
            },
            additionalProperties: false,
        },
    },
    {
        name: 'windows_launch',
        description: 'Start an executable, document or shortcut. Optionally wait for its main window and return it.',
        inputSchema: {
            type: 'object',
            properties: {
                path: { type: 'string', description: 'Executable or document to start.' },
                args: { type: 'array', items: { type: 'string' }, description: 'Command-line arguments.' },
                cwd: { type: 'string', description: 'Working directory.' },
                waitForWindow: { type: 'boolean', description: 'Wait for the main window. Default true.' },
                timeoutMs: { type: 'integer', minimum: 100, maximum: 300000, description: 'How long to wait for the main window. Default 20000.' },
            },
            required: ['path'],
            additionalProperties: false,
        },
    },
    {
        name: 'windows_close_window',
        description: 'Ask a window to close with WM_CLOSE. It may prompt to save; use windows_ui_tree and windows_ui_click for the prompt.',
        inputSchema: {
            type: 'object',
            properties: { window: windowParam },
            required: ['window'],
            additionalProperties: false,
        },
    },
    {
        name: 'run_action_batch',
        description: 'Run an ordered list of desktop actions in one call: focus, move, move_relative, click, drag, scroll, key, keys, type, wait, wait_stable, verify_window, verify_pixel, verify_change. Prefer wait_stable over a fixed wait for a load, a tool run or any screen that changes: it returns when the pixels stop changing, so it is both faster and safer than a guessed duration. Returns every step result, the window state and a post-batch screenshot. This reply already holds the screen after the batch, so do not call windows_screenshot right after a batch; read this image instead. Pass screenshot: false when only the input matters and no image is needed. A guard (on by default) polls the session input tick and the pointer, so it aborts the rest of the batch the moment the user moves the mouse or presses a key (or presses CTRL+ALT+SHIFT+X) and reports interrupted_by_user: true. Set guard: false to turn the guard off.',
        inputSchema: {
            type: 'object',
            properties: {
                steps: {
                    type: 'array',
                    minItems: 1,
                    maxItems: 200,
                    description: 'Ordered steps. Every step needs type; the other fields depend on the type.',
                    items: {
                        type: 'object',
                        properties: {
                            type: {
                                type: 'string',
                                enum: ['focus', 'move', 'move_relative', 'click', 'drag', 'scroll', 'key', 'keys', 'type', 'wait', 'wait_stable', 'verify_window', 'verify_pixel', 'verify_change'],
                                description: 'Step kind.',
                            },
                            window: windowParam,
                            space: { type: 'string', enum: ['screen', 'window'], description: 'screen (default) or window-relative x/y.' },
                            focus: { type: 'boolean', description: 'Bring the window forward before the click. Default true.' },
                            x: { type: 'integer' },
                            y: { type: 'integer' },
                            dx: { type: 'integer', description: 'move_relative horizontal delta.' },
                            dy: { type: 'integer', description: 'move_relative vertical delta.' },
                            exact: { type: 'boolean', description: 'move_relative: snap to the exact delta when the cursor is free. Default true.' },
                            x1: { type: 'integer' },
                            y1: { type: 'integer' },
                            x2: { type: 'integer' },
                            y2: { type: 'integer' },
                            width: { type: 'integer', description: 'verify_change region width.' },
                            height: { type: 'integer', description: 'verify_change region height.' },
                            automationId: { type: 'string', description: 'click step: click this UI Automation element instead of x/y. Patterns first, pixel click as fallback.' },
                            name: { type: 'string', description: 'click step: element name for automationId lookup.' },
                            nameMatch: { type: 'string', enum: ['contains', 'exact', 'regex'] },
                            className: { type: 'string' },
                            controlType: { type: 'string' },
                            index: { type: 'integer', minimum: 0 },
                            button: { type: 'string', enum: ['left', 'right', 'middle'] },
                            double: { type: 'boolean' },
                            smooth: { type: 'boolean' },
                            durationMs: { type: 'integer', minimum: 0, maximum: 60000 },
                            curve: { type: 'number', minimum: 0, maximum: 1 },
                            jitter: { type: 'number', minimum: 0, maximum: 1 },
                            key: { type: 'string', description: 'key step: key name.' },
                            keyAction: { type: 'string', enum: ['press', 'down', 'up', 'hold'] },
                            holdMs: { type: 'integer', minimum: 0, maximum: 60000 },
                            keys: { type: 'string', description: 'keys step: comma separated combos such as CTRL+S, ALT+TAB.' },
                            text: { type: 'string', description: 'type step: text to type.' },
                            intervalMs: { type: 'integer', minimum: 0, maximum: 2000, description: 'type step: delay per character. Default 12-35 ms random (fast). Pass 70-120 only for human-like pacing.' },
                            ms: { type: 'integer', minimum: 0, maximum: 600000, description: 'wait step duration.' },
                            settleMs: { type: 'integer', minimum: 50, maximum: 60000, description: 'wait_stable: how long the pixels must stay unchanged before the step returns. Default 400.' },
                            pollMs: { type: 'integer', minimum: 20, maximum: 2000, description: 'wait_stable: how often to compare the pixels. Default 60.' },
                            changedPercent: { type: 'number', minimum: 0.01, maximum: 100, description: 'wait_stable: percentage of grid cells that must change to count as movement. Default 0.3, about one cell in a 30x15 grid: a short line of new text resets the timer, a blinking caret usually does not.' },
                            minChangedCells: { type: 'integer', minimum: 1, maximum: 2000, description: 'wait_stable: cells that must change before the step calls it movement. Default 2, so a blinking caret does not keep it waiting.' },
                            amount: { type: 'integer', description: 'scroll step wheel notches.' },
                            horizontal: { type: 'boolean' },
                            title: { type: 'string', description: 'verify_window title filter.' },
                            process: { type: 'string', description: 'verify_window process filter.' },
                            color: { type: 'string', description: 'verify_pixel expected #RRGGBB.' },
                            tolerance: { type: 'integer', minimum: 0, maximum: 255, description: 'verify_pixel per-channel tolerance (default 0); wait_stable per-cell luminance tolerance (default 5).' },
                            timeoutMs: { type: 'integer', minimum: 100, maximum: 600000, description: 'verify step timeout.' },
                        },
                        required: ['type'],
                        additionalProperties: true,
                    },
                },
                screenshot: { type: 'boolean', description: 'Return a post-batch screenshot. Default true. Set false when the batch only moves or types and no image is needed; it saves about 0.7 s.' },
                maxWidth: { type: 'integer', minimum: 0, description: 'Downscale the post-batch screenshot wider than this. Default 1920.' },
                stepGapMs: { type: 'integer', minimum: 0, maximum: 2000, description: 'Pause between steps. Default 30 (fast). Raise it to 80-150 only for human-like pacing.' },
                yieldMs: { type: 'integer', minimum: 0, maximum: 10000, description: 'Pause after the last step that still listens for user input. Default 150.' },
                maxSteps: { type: 'integer', minimum: 1, maximum: 500, description: 'Safety cap on the step count. Default 200.' },
                guard: { type: 'boolean', description: 'Abort when the user moves the mouse or presses a key. Default true. Turn it off only for a batch that cannot collide with the user.' },
            },
            required: ['steps'],
            additionalProperties: false,
        },
    },
    {
        name: 'get_user_activity_state',
        description: 'Report real user idle time from GetLastInputInfo plus the active foreground window. Call it before a proactive or background task so the task never fights the user for the mouse and keyboard.',
        inputSchema: { type: 'object', properties: {}, additionalProperties: false },
    },
    {
        name: 'wait_for_user_idle',
        description: 'Block until the user has been idle for idleMs (default 5000), then return. Times out with stage "timeout" when the user keeps working. Use it before any unattended task that moves the pointer or types.',
        inputSchema: {
            type: 'object',
            properties: {
                idleMs: { type: 'integer', minimum: 0, maximum: 86400000, description: 'Required idle time in milliseconds. Default 5000.' },
                timeoutMs: { type: 'integer', minimum: 100, maximum: 86400000, description: 'How long to wait for that idle period. Default 60000.' },
                pollMs: { type: 'integer', minimum: 25, maximum: 1000, description: 'Idle sampling interval. Default 100.' },
            },
            additionalProperties: false,
        },
    },
    {
        name: 'launch_and_inspect_app',
        description: 'Launch an .exe (or a document) and verify it came up: waits for the main window to appear, uncloak and settle, then returns the window state, a live screenshot, the UI Automation elements and optional batch steps run against it. Startup, exit and UAC failures come back with a stage field instead of hanging.',
        inputSchema: {
            type: 'object',
            properties: {
                path: { type: 'string', description: 'Executable, document or shortcut to start. Bare names such as notepad.exe resolve through PATH.' },
                args: { type: 'array', items: { type: 'string' }, description: 'Command-line arguments.' },
                cwd: { type: 'string', description: 'Working directory.' },
                timeoutMs: { type: 'integer', minimum: 500, maximum: 300000, description: 'How long to wait for the main window. Default 30000.' },
                settleMs: { type: 'integer', minimum: 0, maximum: 15000, description: 'Extra render time after the window appears. Default 700.' },
                maxWidth: { type: 'integer', minimum: 0, description: 'Downscale the screenshot wider than this. Default 1920.' },
                maxElements: { type: 'integer', minimum: 0, maximum: 2000, description: 'UI Automation elements to return. Default 150.' },
                screenshot: { type: 'boolean', description: 'Capture the window. Default true.' },
                closeAfter: { type: 'boolean', description: 'Close the window when the inspection and steps finish. Default false.' },
                steps: {
                    type: 'array',
                    minItems: 1,
                    maxItems: 200,
                    description: 'Optional run_action_batch steps to run against the launched window before reporting. A focus step without a window targets the launched window.',
                    items: { type: 'object', properties: { type: { type: 'string' } }, required: ['type'], additionalProperties: true },
                },
                stepGapMs: { type: 'integer', minimum: 0, maximum: 2000, description: 'Pause between batch steps. Default 40.' },
                yieldMs: { type: 'integer', minimum: 0, maximum: 10000, description: 'Input yield window after the last step. Default 250.' },
                guard: { type: 'boolean', description: 'Abort the batch when the user moves the mouse or presses a key. Default true.' },
            },
            required: ['path'],
            additionalProperties: false,
        },
    },
    {
        name: 'add_task',
        description: 'Add an intention to the disk-backed task queue so it survives restarts and chat context loss. Give it a run payload and the runner executes it on its own once the user is idle. Example: queue "check Discord when the user is away" with run.steps, then read it back with list_tasks.',
        inputSchema: {
            type: 'object',
            properties: {
                text: { type: 'string', description: 'What to do. One clear sentence.' },
                id: { type: 'string', description: 'Optional stable id. Omit to get task-<n>.' },
                status: { type: 'string', enum: ['pending', 'active', 'done', 'blocked'], description: 'Starting status. Default pending.' },
                priority: { type: 'number', description: 'Higher runs first. Default 0.' },
                notes: { type: 'string', description: 'Extra context for the later run.' },
                dueAt: { type: 'string', description: 'Optional ISO timestamp. The task waits until then.' },
                run: {
                    type: 'object',
                    description: 'What the runner executes when the task comes due. Without it the task is only a note for the AI.',
                    properties: {
                        action: { type: 'string', enum: ['run_action_batch', 'launch_and_inspect'], description: 'Default run_action_batch.' },
                        steps: { type: 'array', description: 'run_action_batch steps.', items: { type: 'object', properties: { type: { type: 'string' } }, required: ['type'], additionalProperties: true } },
                        payload: { type: 'object', description: 'Extra fields for the action, such as path for launch_and_inspect.', additionalProperties: true },
                    },
                    additionalProperties: false,
                },
                idleMs: { type: 'integer', minimum: 0, description: 'How long the user must be idle before the runner starts. Default 60000.' },
                restoreFocus: { type: 'boolean', description: 'Return focus to the window that was in front before the run. Default true.' },
                maxAttempts: { type: 'integer', minimum: 1, maximum: 20, description: 'Failed runs before the task is marked blocked. Default 3.' },
            },
            required: ['text'],
            additionalProperties: false,
        },
    },
    {
        name: 'list_tasks',
        description: 'List queued tasks from the disk-backed store. Cancelled tasks stay hidden unless includeCancelled is true.',
        inputSchema: {
            type: 'object',
            properties: {
                status: { type: 'string', enum: ['pending', 'active', 'done', 'blocked'], description: 'Only tasks in this status.' },
                includeCancelled: { type: 'boolean', description: 'Also return the cancelled id list. Default false.' },
            },
            additionalProperties: false,
        },
    },
    {
        name: 'update_task',
        description: 'Change the text, status, notes, priority or due time of a queued task. Fails for a cancelled task: never bring one back.',
        inputSchema: {
            type: 'object',
            properties: {
                id: { type: 'string', description: 'Task id.' },
                text: { type: 'string' },
                status: { type: 'string', enum: ['pending', 'active', 'done', 'blocked'] },
                notes: { type: 'string' },
                priority: { type: 'number' },
                dueAt: { type: 'string' },
            },
            required: ['id'],
            additionalProperties: false,
        },
    },
    {
        name: 'cancel_task',
        description: 'Cancel a queued task and drop it for good: it leaves the queue at once, its id becomes a tombstone, and add_task or update_task refuse that id later. Use it the moment the user says to forget the task.',
        inputSchema: {
            type: 'object',
            properties: {
                id: { type: 'string', description: 'Task id to cancel.' },
                reason: { type: 'string', description: 'Optional reason, reported once.' },
            },
            required: ['id'],
            additionalProperties: false,
        },
    },
    {
        name: 'purge_cancelled_tasks',
        description: 'Erase the cancelled tombstones so the id can be used again. Only do this when the user asks for a clean store.',
        inputSchema: { type: 'object', properties: {}, additionalProperties: false },
    },
    {
        name: 'run_due_tasks',
        description: 'Run the proactive loop once, now: take the highest-priority pending task that has a run payload and is due, wait until the user is idle, then run its batch with the guard on. The server also calls this on a timer, so a queued task runs without a tool call. Returns what ran, what was skipped and why.',
        inputSchema: {
            type: 'object',
            properties: {
                force: { type: 'boolean', description: 'Skip the idle gate and the quota gap. Use only when the user asked for the task now.' },
            },
            additionalProperties: false,
        },
    },
    {
        name: 'get_task_runner_state',
        description: 'Report the proactive runner: on or off, timer interval, the current run, the last skip reason, and quota usage (runs in the last hour, minimum gap between runs).',
        inputSchema: { type: 'object', properties: {}, additionalProperties: false },
    },
];

const actions = {
    run_powershell: { action: 'shell', timeout: 620000 },
    get_clipboard: { action: 'clipboard_get', timeout: 30000 },
    set_clipboard: { action: 'clipboard_set', timeout: 30000 },
    move_resize_window: { action: 'window_set_rect', timeout: 30000 },
    windows_list_windows: { action: 'list_windows', timeout: 30000 },
    windows_list_monitors: { action: 'list_monitors', timeout: 30000 },
    windows_screenshot: { action: 'screenshot', timeout: 60000 },
    windows_focus_window: { action: 'focus_window', timeout: 30000 },
    windows_click: { action: 'click', timeout: 60000 },
    windows_move_relative: { action: 'move_relative', timeout: 60000 },
    windows_drag: { action: 'drag', timeout: 60000 },
    windows_scroll: { action: 'scroll', timeout: 60000 },
    windows_key: { action: 'key', timeout: 90000 },
    windows_type: { action: 'type', timeout: 90000 },
    windows_keys: { action: 'keys', timeout: 60000 },
    windows_ui_tree: { action: 'ui_tree', timeout: 120000 },
    windows_ui_find: { action: 'ui_find', timeout: 120000 },
    windows_ui_click: { action: 'ui_click', timeout: 120000 },
    windows_ui_set_value: { action: 'ui_set_value', timeout: 120000 },
    windows_ui_focus: { action: 'ui_focus', timeout: 120000 },
    windows_ui_wait: { action: 'ui_wait', timeout: 320000 },
    windows_ui_text: { action: 'ui_text', timeout: 120000 },
    windows_zoom: { action: 'zoom', timeout: 120000 },
    windows_wait_for_window: { action: 'wait_for_window', timeout: 320000 },
    windows_launch: { action: 'launch', timeout: 320000 },
    windows_close_window: { action: 'close_window', timeout: 30000 },
    run_action_batch: { action: 'run_action_batch', timeout: 600000 },
    get_user_activity_state: { action: 'activity', timeout: 30000 },
    wait_for_user_idle: { action: 'wait_for_idle', timeout: 900000 },
    launch_and_inspect_app: { action: 'launch_and_inspect', timeout: 900000 },
};

async function callTool(name, args) {
    const local = taskTools[name];
    if (local) {
        return { content: [{ type: 'text', text: JSON.stringify(await local(args ?? {})) }] };
    }
    const entry = actions[name];
    if (!entry) throw new Error(`Unknown tool: ${name}`);
    const result = await serial(() => callPowerShellWarm(entry.action, args, entry.timeout));
    const shotPath = name === 'windows_screenshot' || name === 'windows_zoom'
        ? result.path
        : name === 'run_action_batch' || name === 'launch_and_inspect_app'
            ? (result.screenshot?.path ?? result.batch?.screenshot?.path)
            : null;
    if (shotPath && !result.screenshot?.error) {
        const png = await readFile(shotPath);
        return {
            content: [
                { type: 'image', data: png.toString('base64'), mimeType: 'image/png' },
                { type: 'text', text: JSON.stringify(result) },
            ],
        };
    }
    return { content: [{ type: 'text', text: JSON.stringify(result) }] };
}

function send(message) {
    process.stdout.write(`${JSON.stringify(message)}\n`);
}

const rl = readline.createInterface({ input: process.stdin, crlfDelay: Infinity });

rl.on('line', async (line) => {
    if (!line.trim()) return;
    let message;
    try {
        message = JSON.parse(line);
    } catch {
        return;
    }
    const { id, method, params } = message;

    if (method === 'initialize') {
        send({
            jsonrpc: '2.0',
            id,
            result: {
                protocolVersion: '2024-11-05',
                capabilities: { tools: {} },
                serverInfo: { name: 'windows-desktop', version: '2.2.0' },
            },
        });
        warmWorker();
        return;
    }
    if (method === 'notifications/initialized') return;
    if (typeof method === 'string' && method.startsWith('notifications/')) return;
    if (method === 'ping') {
        send({ jsonrpc: '2.0', id, result: {} });
        return;
    }
    if (method === 'tools/list') {
        send({ jsonrpc: '2.0', id, result: { tools } });
        return;
    }
    if (method === 'resources/list') {
        send({ jsonrpc: '2.0', id, result: { resources: [] } });
        return;
    }
    if (method === 'prompts/list') {
        send({ jsonrpc: '2.0', id, result: { prompts: [] } });
        return;
    }
    if (method === 'tools/call') {
        const name = params?.name;
        const args = params?.arguments ?? {};
        try {
            const result = await callTool(name, args);
            send({ jsonrpc: '2.0', id, result });
        } catch (error) {
            const details = error?.details;
            send({
                jsonrpc: '2.0',
                id,
                result: {
                    content: [{ type: 'text', text: details ? JSON.stringify(details) : String(error?.message || error) }],
                    isError: true,
                },
            });
        }
        return;
    }
    if (method === 'shutdown') {
        send({ jsonrpc: '2.0', id, result: {} });
        process.exit(0);
    }
    if (id !== undefined) {
        send({ jsonrpc: '2.0', id, error: { code: -32601, message: `Method not found: ${method}` } });
    }
});

// The proactive loop. It is unref'd, so it never keeps the process alive on its
// own, and it only spawns PowerShell when a due task exists.
const runnerTimer = setInterval(() => {
    if (!RUNNER.enabled) return;
    tickRunner().catch(() => { });
}, RUNNER.intervalMs);
if (typeof runnerTimer.unref === 'function') runnerTimer.unref();
