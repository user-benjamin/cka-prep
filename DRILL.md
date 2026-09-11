# CKA Drill Protocol

How to run a closed-book drill session with Claude. Point Claude at this file:
**"Follow DRILL.md — next unattempted question"** (or name a domain + question number).

## Why this exists

The repo notes and example-questions were AI-generated. Reading them produced no
retention — two failed exam attempts. This protocol forces *retrieval*: I produce
answers from memory, Claude reviews. The repo is the answer key, not study material.

## The rules

1. **Closed-book.** I do NOT open this repo's notes, practice files, or example-question
   solutions until after I've committed an answer. No asking Claude to generate YAML.
2. **kubernetes.io/docs is allowed** — the real exam allows it. When I use it, I say
   which fields I had to look up. Those are the gaps.
3. **One question at a time**, pulled from `*/example-questions/questions.md`.
4. I answer in my reply — YAML, commands, or prose as the question asks. From memory first.
5. **Claude marks it**: every error named, conceptual misses explained Socratically
   (questions back at me, not just the fix). Syntax-only lookups Claude just gives me.
6. If I paste back a barely-changed answer, Claude stops me and narrows to one field
   at a time. No moving on until the current object is right.
7. Short sessions are fine. 2–3 questions done properly beats a burnout run.

## Question bank

| Domain | File | Count |
|---|---|---|
| Cluster Architecture | `01-cluster-architecture/example-questions/questions.md` | ? |
| Installation | `02-installation/example-questions/questions.md` | ? |
| Workloads & Scheduling | `03-workloads-scheduling/example-questions/questions.md` | ? |
| Services & Networking | `04-services-networking/example-questions/questions.md` | ? |
| Storage | `05-storage/example-questions/questions.md` | 7 |
| Troubleshooting | `06-troubleshooting/example-questions/questions.md` | ? |

Priority order (from the 30% attempt): Services & Networking → Cluster Architecture →
Troubleshooting. Storage is small but feeds Troubleshooting.

## Progress log

| Date | Domain | Q# | Result | What I missed / to revisit |
|---|---|---|---|---|
| 2026-09-10 | Storage | 1 | partial | PV is not namespaced; PVC needs `resources.requests.storage`; `storageClassName` must *match* (not `""`); pod mounts the PVC via `persistentVolumeClaim.claimName`, never re-declares the backend; `hostPath` casing (proofreading blind spot) |
| 2026-09-10 | Storage | 2 | partial | `describe` (not `get`) to find *why* something is stuck — read Events; `Pending` = bound to nothing; `WaitForFirstConsumer` waits for a consuming pod to be *scheduled* — the fix is *create* a pod, nothing is broken |

## Recurring habits to drill (not question-specific)

- After writing any manifest, eyes stop on each camelCase field name — check the humps
  (`hostPath`, `claimName`, `storageClassName`).
- Memorize object *skeletons* + imperative generators (`kubectl run/create/expose`,
  `--dry-run=client -o yaml > f.yaml`). Look up fiddly nesting.
- "Why is X stuck" always starts with `kubectl describe X` → Events.
