.pragma library

var MAX_RUNS = 50;
var RECENT_ROWS = 6;

function isActive(run) {
    return ["pending", "running", "blocked", "created"].includes(run.status);
}

function isFailed(run) {
    return run.status === "failure" || run.status === "error";
}

function firstLine(text) {
    return String(text || "").split("\n")[0].trim();
}

function runTitle(pipeline) {
    if (pipeline.event === "cron" && pipeline.cron)
        return pipeline.cron;
    if (pipeline.event === "tag" || pipeline.event === "release")
        return String(pipeline.ref || "").replace("refs/tags/", "");
    return firstLine(pipeline.title) || firstLine(pipeline.message);
}

function normalizeWorkflows(workflows) {
    const list = workflows || [];
    const sameName = new Set(list.map(workflow => workflow.name)).size === 1;
    return list.map(workflow => {
        const matrix = Object.values(workflow.environ || {}).join(", ");
        return {
            pid: workflow.pid,
            label: !matrix ? workflow.name : sameName ? matrix : workflow.name + ": " + matrix,
            state: workflow.state,
            started: workflow.started || 0,
            finished: workflow.finished || 0,
            steps: (workflow.children || []).filter(step => step.type !== "service").map(step => ({
                        pid: step.pid,
                        name: step.name,
                        state: step.state,
                        started: step.started || 0,
                        finished: step.finished || 0
                    }))
        };
    });
}

function normalize(repo, pipeline) {
    return {
        id: pipeline.id,
        repoId: repo.id,
        repo: repo.full_name,
        number: pipeline.number,
        status: pipeline.status,
        event: pipeline.event,
        branch: pipeline.branch || "",
        title: runTitle(pipeline),
        created: pipeline.created || 0,
        updated: pipeline.updated || 0,
        started: pipeline.started || 0,
        finished: pipeline.finished || 0,
        workflows: normalizeWorkflows(pipeline.workflows)
    };
}

function parseEvent(message) {
    const text = message.trim();
    if (!text.startsWith("data:"))
        return null;
    try {
        const data = JSON.parse(text.slice(5));
        return data.repo && data.pipeline && data.pipeline.id ? normalize(data.repo, data.pipeline) : null;
    } catch (e) {
        return null;
    }
}

function parseSnapshot(text) {
    return JSON.parse(text).filter(entry => entry.repo && entry.pipeline).map(entry => normalize(entry.repo, entry.pipeline));
}

function merge(runs, run) {
    const existing = runs.find(r => r.id === run.id);
    if (existing) {
        if (!isActive(existing) && isActive(run))
            return runs;
        if (run.updated < existing.updated)
            return runs;
        if (run.workflows.length === 0)
            run = Object.assign({}, run, {
                workflows: existing.workflows
            });
    }
    return runs.filter(r => r.id !== run.id).concat([run]).sort((a, b) => b.id - a.id);
}

function trim(runs, ackAt) {
    return runs.filter((run, index) => index < MAX_RUNS || isActive(run) || isUnseenFailure(run, ackAt));
}

function applySnapshot(runs, snapshot) {
    const known = new Set(snapshot.map(run => run.id));
    const newest = snapshot.reduce((max, run) => Math.max(max, run.id), 0);
    const kept = runs.filter(run => !isActive(run) || known.has(run.id) || run.id > newest);
    return snapshot.reduce(merge, kept);
}

function latestFinish(runs) {
    return runs.reduce((max, run) => Math.max(max, run.finished), 0);
}

function isUnseenFailure(run, ackAt) {
    return isFailed(run) && (run.finished || run.updated) > ackAt;
}

function activeRuns(runs) {
    const rank = run => run.status === "running" ? 0 : run.status === "blocked" ? 1 : 2;
    return runs.filter(isActive).sort((a, b) => rank(a) - rank(b) || b.started - a.started || b.id - a.id);
}

function unseenFailures(runs, ackAt) {
    return runs.filter(run => isUnseenFailure(run, ackAt));
}

function sameRuns(a, b) {
    return a.map(run => run.id).join() === b.map(run => run.id).join();
}

function recentRuns(runs, ackAt) {
    const seen = new Set();
    const recent = [];
    for (const run of runs) {
        if (isActive(run) || isUnseenFailure(run, ackAt))
            continue;
        const key = [run.repo, run.event, run.event === "cron" ? run.title : run.branch].join("|");
        if (seen.has(key))
            continue;
        seen.add(key);
        recent.push(run);
        if (recent.length === RECENT_ROWS)
            break;
    }
    return recent;
}

function isWaiting(item) {
    return item.state === "pending" || item.state === "created";
}

function didFail(item) {
    return item.state === "failure" || item.state === "error" || item.state === "killed";
}

function currentItem(items) {
    const running = items.filter(item => item.state === "running");
    return {
        item: running[0] || items.find(isWaiting),
        more: running.length > 1 ? " +" + (running.length - 1) : ""
    };
}

function doneCount(run) {
    return run.workflows.filter(workflow => workflow.state !== "running" && !isWaiting(workflow)).length;
}

function currentStep(run) {
    if (run.status === "blocked")
        return "needs approval";
    if (run.status !== "running")
        return "queued";
    const workflow = currentItem(run.workflows);
    if (!workflow.item)
        return "";
    if (run.workflows.length > 1)
        return workflow.item.label + workflow.more;
    const step = currentItem(workflow.item.steps);
    return step.item ? step.item.name + step.more : "";
}

function failureText(run) {
    const failed = run.workflows.filter(didFail);
    if (run.workflows.length < 2 || failed.length === 0)
        return shortRepo(run) + " failed";
    return shortRepo(run) + " · " + (failed.length === 1 ? failed[0].label : failed.length + " of " + run.workflows.length) + " failed";
}

function visibleWorkflows(run) {
    if (isActive(run))
        return run.workflows;
    return run.workflows.filter(didFail).map(workflow => Object.assign({}, workflow, {
                steps: workflow.steps.filter(didFail)
            }));
}

function shortRepo(run) {
    return run.repo.split("/").pop();
}

function clock(seconds) {
    const total = Math.max(0, Math.floor(seconds));
    const h = Math.floor(total / 3600);
    const m = Math.floor(total / 60) % 60;
    const s = String(total % 60).padStart(2, "0");
    return h > 0 ? h + ":" + String(m).padStart(2, "0") + ":" + s : m + ":" + s;
}

function elapsed(item, now) {
    return item.started ? clock((item.finished || now) - item.started) : "";
}

function ago(timestamp, now) {
    const seconds = Math.max(0, now - timestamp);
    if (seconds < 60)
        return "just now";
    if (seconds < 3600)
        return Math.floor(seconds / 60) + "m ago";
    if (seconds < 86400)
        return Math.floor(seconds / 3600) + "h ago";
    return Math.floor(seconds / 86400) + "d ago";
}

function statusIcon(status) {
    switch (status) {
    case "success":
        return "check_circle";
    case "failure":
    case "error":
        return "error";
    case "blocked":
        return "front_hand";
    case "killed":
    case "canceled":
    case "declined":
        return "cancel";
    case "skipped":
        return "do_not_disturb_on";
    case "running":
        return "play_circle";
    default:
        return "schedule";
    }
}

function runUrl(serverUrl, run) {
    return serverUrl.replace(/\/+$/, "") + "/repos/" + run.repoId + "/pipeline/" + run.number;
}
