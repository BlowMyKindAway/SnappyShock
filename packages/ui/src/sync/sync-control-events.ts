import { type SyncEvent } from "@/lib/opencode/events"
import type { ControlStreamSyncEvent } from "@/lib/snapyshockEvents"
import { applyWaitingPageEvent } from "./global-blocking-requests"
import { applySessionAssistEvent } from "./pending-session-assists"
import { runGroupOf, useWorkflowRunsStore } from "@/lib/workflows/store"
import { resolveCachedSessionDirectory } from "./event-routing-index"
import { notifyWaitingPage } from "./sync-request-notifications"

type ControlStreamOnlyEvent = Exclude<ControlStreamSyncEvent, { type: "session.patched" }>

export const isControlStreamOnlyEvent = (payload: SyncEvent): payload is ControlStreamOnlyEvent => (
  payload.type === "snapyshock.page-waiting"
  || payload.type === "snapyshock.page-settled"
  || payload.type === "snapyshock.session-assist"
  || payload.type === "snapyshock.workflow-run"
  || payload.type === "snapyshock.workflow-run-removed"
)

export const applyControlStreamOnlyEvent = (payload: ControlStreamOnlyEvent): void => {
  switch (payload.type) {
    case "snapyshock.page-waiting":
    case "snapyshock.page-settled":
      applyWaitingPageEvent(payload, resolveCachedSessionDirectory)
      if (payload.type === "snapyshock.page-waiting") notifyWaitingPage(payload)
      return
    case "snapyshock.session-assist":
      applySessionAssistEvent(payload.properties, resolveCachedSessionDirectory)
      return
    case "snapyshock.workflow-run":
      useWorkflowRunsStore.getState().apply(payload.properties.run)
      return
    case "snapyshock.workflow-run-removed":
      useWorkflowRunsStore.getState().remove(runGroupOf(payload.properties), payload.properties.runId)
      return
  }
}
