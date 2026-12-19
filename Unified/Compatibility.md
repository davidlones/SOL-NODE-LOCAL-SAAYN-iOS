# Local schema v1

These are internal Swift contracts. No Android wire compatibility or controller authorization is implied.

## Requests

A user can type /status, /storage, /battery, /network, /saayn, /capabilities or /android followed by precisely one case-sensitive Op raw value. No arguments or alternate target accepted. /python only opens the editor. The authoritative caller is assigned by code. User reads are listed by /capabilities. Script policy exposes discovery, status, network, storage and battery. Model policy exposes discovery, status and inference status. No peer grants. Only the local user and the manual broker tester invoke these new read APIs. Existing learned strings remain limited to validated /ask and /readme grammar.

## Results

Core/Unified.swift defines the Codable source of truth. Observation v1 carries requestID, callID, operation, target, provider, capturedAt, status, optional value, unit, freshness (seconds at validation), source, optional error and simulated. IDs are UUID strings. Dates in local JSON are seconds from Apple's reference date. Reading is a Swift tagged enum with battery (Double fraction and charging state), bytes (Int64 free), text (String) or failure. Invalid, future by more than one second or older than 30 seconds cannot produce a successful measurement. Text reports are display summaries. The network observation samples current path state, not internet reachability. No peer can supply these structures. No raw measurement enters SAAYN automatically.

The actor rejects duplicate request IDs within a bounded window, applies a three-operation budget including retries and rechecks cancellation and deadline at await boundaries. The eight-second deadline is cooperative. A stalled non-cooperative provider can overrun it. Local UI actions with side effects are separate from read discovery. The two-stage UUID fixture is host-only. A cancelled or rejected request throws instead of saving a fabricated measurement.

## Persistence and cloud

Saved snapshots retain history.json. New Turn observations are optional. A separate active-v62.json stores a protected active copy at version 1. Cells, alerts and the last submission use separate v1 files. Interrupted cloud sends become uncertain, never replayed. Only a fresh explicit send permits transport. No automatic recovery of partial response text after process termination. The preview is the exact HTTP JSON body. The app performs a bounded HTTPS health check on the fixed host first, requires status 200 and JSON ok=true, refuses redirects and then requires HTTP 200 with text/event-stream. This health criterion remains unverified live. Replies may contain untrusted text and cannot authorize operations. The server receives the selected session ID even with persistence off. Use a new session for a separate context.
