# Cadence watchOS companion

Prototype: the watch logs strength sets and runs the rest timer. Nothing else — no coaching, charts, plan editing, or history on the watch.

## What it does

- Shows the session the phone started, with target sets, reps, and weight.
- Logs sets from the wrist (reps, weight, RPE); each completed set goes to the phone as it happens.
- Rest timer starts when a set is done, survives the watch sleeping, and plays a haptic when finished.

## What it doesn't do

- Can't start a session on its own — with no active session it shows an empty state.
- Keeps no history and edits nothing — the phone's store is the source of truth.

## Sync

The watch talks to the phone only through versioned messages over WatchConnectivity. The phone pushes a session snapshot when a session starts or changes, and the watch sends logged sets back immediately when reachable, queued when not.
