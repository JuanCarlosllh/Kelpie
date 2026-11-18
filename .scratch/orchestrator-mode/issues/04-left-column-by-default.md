# 04: Worker list as a left column by default

**What to build:** `orchestrator.worker-placement` defaults to `left`, and the column layout fits the rows of ticket 03.

**Blocked by:** 03

**Status:** done

- [x] A user who never chose a placement gets the left column.
- [x] A user who chose a placement keeps it.
- [x] In a column, the key and time share the first line, and the summary, project and step, message and chips each get their own.
- [x] Bottom and right still work.
- [x] `orchestrator.md` and `settings.md` give the new default.
