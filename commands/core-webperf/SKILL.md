---
name: core-webperf
description: Find the cause of measured slowness in a web or desktop interface
argument-hint: "[url, screen or report file]"
disable-model-invocation: true
---

Target: $ARGUMENTS

Use this when something is measurably slow. If there is no measurement yet, get one first or say that the result will only be a list of possible causes.

Send the target and any files (Lighthouse JSON, PageSpeed JSON, a trace) to the `performance-auditor` agent. It uses `performance-optimization`.

- **With measurements or a running page:** it reports real numbers, each labelled with its source.
- **With source code only:** it lists possible causes and marks every score as not measured.

Return the report as it came. Fixes are separate work, one at a time, each measured before and after.
