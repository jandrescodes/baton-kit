# Architecture: system shape, communication and decisions

Decisions that are expensive to reverse and taken before writing code, or when
a system outgrows its shape. For structure inside one codebase (layers, modules,
patterns) read `code.md`. Same rule as everywhere: start from a smell or a
measured need found in the real system, never from the name of an architecture.
The brakes in `SKILL.md` apply first, and YAGNI weighs most here.

## Smell → strategy → when NOT to apply

### System shape and boundaries

| Smell (found by reading)                                                                | Consider                                                                                                           | Do NOT when                                                                              |
| --------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------ | ---------------------------------------------------------------------------------------- |
| A small team, one deployable, and pressure to "go microservices"                        | A modular monolith: modules with explicit public APIs and enforced dependency rules; split later along those seams | Measured need for independent scaling, deploy cadence, fault isolation or team autonomy. |
| Services that share one database or must call each other in a chain to answer a request | Merge them (a distributed monolith pays both costs), or give each its own data and talk through contracts          | The "services" are really modules of one deployable, by decision.                        |
| One module reaches into another's internals and the dependencies form cycles            | A public API per module, hidden internals, and a dependency-rule test in CI                                        | A tiny codebase with one module.                                                         |
| The same word means different things in different parts of the system                   | Bounded contexts with translation at the boundary                                                                  | A small domain where each concept has one meaning.                                       |
| A legacy or external model leaks into your domain                                       | An anti-corruption layer (adapter plus translation) at the edge                                                    | The external model is stable and is your domain.                                         |
| A full rewrite is proposed                                                              | A strangler: route one slice at a time to the new part, behind characterization tests                              | The system is small enough to replace in one release with a rollback plan.               |
| Business-heavy rules are tangled with CRUD plumbing                                     | Rich domain model or aggregates only in the core domain; keep the rest simple CRUD                                 | The domain is plain data entry: DDD tactics there are ceremony.                          |

### Communication and data flow

| Smell (found by reading)                                               | Consider                                                                                                     | Do NOT when                                                    |
| ---------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------ | -------------------------------------------------------------- |
| A caller waits for work whose result it does not need now              | Asynchronous messaging: a queue or events, with idempotent consumers                                         | It needs the answer to continue, or one transaction covers it. |
| Several consumers depend on what an event looks like                   | Versioned event contracts; events state facts that happened; choose notification or carried-state on purpose | One producer, one consumer, deployed together.                 |
| A business process spans services and one step fails midway            | A saga: ordered steps with compensations, or an orchestrated workflow with durable state                     | A single database transaction can cover it.                    |
| A screen needs data owned by several services                          | API composition, or a read model/replica fed by events                                                       | Everything lives in one database already.                      |
| Everything is demanded to be strongly consistent, or nothing is stated | Decide per case: strong where money or stock moves, eventual (and said so) elsewhere                         | Never leave it unstated.                                       |
| Clients poll an endpoint every few seconds for changes                 | Push: server-sent events, WebSocket or a webhook                                                             | Changes are rare and polling is cheap.                         |
| One slow or failing dependency drags everything down                   | Timeouts, bulkheads (separate pools), fallbacks and a circuit breaker (see `backend.md`)                     | An in-process dependency.                                      |

### Quality attributes and decisions

| Smell (found by reading)                                                                | Consider                                                                                                       | Do NOT when                                                                              |
| --------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------- |
| A decision was made in chat and nobody remembers why; it gets reopened every few months | An ADR: context, decision, options considered, consequences, status. Short, in the repository                  | A reversible or trivial choice.                                                          |
| "It must be fast and scalable" with no numbers                                          | Quality attributes as measurable scenarios (e.g. p95 under 300 ms at N users); design for the top two or three | Inventing numbers: ask, or state the assumption.                                         |
| Scaling work starts before anything was measured                                        | Measure, then in order: fix the query, cache, scale up, read replicas, and only then shard or split            | A bottleneck is measured and the cheaper steps are exhausted.                            |
| A framework, vendor or database is chosen by fashion                                    | Compare on needs, team skills, cost to leave (lock-in), maintenance and community; default to boring tech      | A prototype meant to be thrown away.                                                     |
| Boundaries erode and nobody notices until it hurts                                      | Fitness functions in CI: dependency rules, cycle detection, size or latency budgets                            | A tiny codebase.                                                                         |
| High availability, multi-region or zero downtime is assumed                             | State the availability target and the acceptable data loss and recovery time first, then design to them        | There is no such target: a single instance and a tested restore may be the right answer. |
| A runtime is chosen (servers, containers, serverless) without asking who operates it    | The simplest runtime the team can actually run, monitor and recover                                            | The team already operates a platform that fits.                                          |

## Principles as lenses

| Principle                             | Look for                                                                                 | Brake / do NOT when                                                         |
| ------------------------------------- | ---------------------------------------------------------------------------------------- | --------------------------------------------------------------------------- |
| Conway's law                          | Module or service boundaries that fight how the teams communicate                        | One person or team owns everything.                                         |
| Last responsible moment               | A hard-to-reverse choice made early, with no information to support it                   | Waiting is itself costly (a public contract, a schema that will hold data). |
| Prefer reversible decisions           | A one-way door taken as if it were a two-way door (and the opposite)                     | -                                                                           |
| Boring technology                     | Several new technologies adopted in one project, each with a learning and operating cost | The new technology is the point of the project.                             |
| Dependencies point inward             | The domain depending on frameworks, transport or storage                                 | A thin glue layer or a script.                                              |
| High cohesion, low coupling           | Things that change together live apart, or two modules change in lockstep                | -                                                                           |
| Architecture evolves                  | A diagram nobody updates; rules nobody checks                                            | A system that will not change.                                              |
| Simplest thing that meets the numbers | Components added for resilience or scale that no target asked for                        | A requirement or a measurement asks for it.                                 |
