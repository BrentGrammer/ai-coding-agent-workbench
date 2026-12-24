# Qwen 4 on the GPU box

Plan agreed on 2026-12-24. The code changes are done. The real-box checks have started.

## Start here

- **Status:** working in Pi on this computer and on the EC2 box, tested on 2026-12-24.
- **Branch:** merged into `main`.
- **Remaining:** the checks at the end of this page.
- **Who deploys:** the user runs `workbench llm up` and other cloud commands. Agents must not use AWS credentials.
- **Not part of this work:** replacing the EC2 workbench box, and comparing Qwen 3.8 with Qwen 4 on coding tasks.

## Goal

Try Qwen 4 on the cloud GPU boxes and make it their default model. Keep Qwen 3.8 available.

## Decisions

| Topic | Decision |
|---|---|
| Model | `qwen4:35b-a3b`, Ollama's standard 4-bit version |
| GPU box default | Qwen 4 |
| Qwen 3.8 | Still available on the GPU box by setting the model at startup |
| Running on your own computer | Stays an option and stays on Qwen 3.8 |
| AWS box | Keep `g6e.xlarge` (48 GB) |
| AWS disk | Raise from 75 GB to 100 GB |
| Context | 262K for Qwen 4, 131K for Qwen 3.8 |
| Working memory compression | Off (`f16`) for Qwen 4. No change for Qwen 3.8 |
| Thinking level | Starts at `high` for Qwen 4 and `medium` for Qwen 3.8. Can be changed during a session |
| Model server | Ollama. Not moving to llama.cpp |
| Stored models | Kept in S3 until deleted by hand |
| Models per box | One at a time, chosen at startup |
| Branch | Based on `main`, because `optional-skills-tools` needs it too |

## Why this model

It is the only open Qwen 4 model so far, released on 2026-12-03 under Apache 2.0. Scores are from [Qwen's own chart](https://huggingface.co/Qwen/Qwen4-35B-A3B), not independent tests.

| Test | Qwen 3.8 27B | Qwen4-35B-A3B |
|---|---|---|
| DeepSWE v1.1 | 42.2 | 61.8 |
| Terminal Bench 4.1 | 5.6 | 21.2 |
| NL2Repo | 42.3 | 51.7 |
| FrontierCode-AA 2.0 | 14.9 | 16.1 |

We found no solid evidence that it matches Claude Opus 4.8.

Qwen3.8-Flash-Next was ruled out. Its smallest Ollama download is 105 GB, so it needs a larger and more expensive box.

## Why `high` thinking

Qwen 4 offers `off`, `low`, `high` and `xhigh`. It has no `medium`. `high` is its default and the closest match to the `medium` we use for Qwen 3.8.

## Known risk: failed tool calls

Agents use tool calls to edit files and run commands. [One tester](https://github.com/ollama/ollama/issues/16383) ran 168 small coding tasks with Qwen 4 on Ollama 0.40.21. Tool calls failed in 21% of them on `high`, 8% on `low` and none with thinking off.

If this happens in real work, lower the thinking level or turn it off during the session.

llama.cpp was considered as a replacement for Ollama. We found no test showing it is more reliable with Qwen 4, so it is not worth the extra setup now.

## Hardware and cost

- **GPU memory:** the download is 37 GB, up from about 18 GB. By our estimate a 262K context adds about 5 GB, so it should fit on a 48 GB card. We found no test on this card.
- **24 GB boxes:** ruled out. They would need a much smaller context and extra tuning.
- **Hourly price:** no change. AWS is about $1.86 on-demand and DigitalOcean is about $1.57.
- **Extra storage:** roughly $1 a month for the second model in S3. The larger disk adds less than a cent an hour.

## Choosing the model

The proposed setting is `WORKBENCH_LLM_MODEL`:

```shell
# Qwen 4, the default
workbench llm up

# Qwen 3.8
WORKBENCH_LLM_MODEL=qwen3.8:27b workbench llm up
```

To switch, run `workbench llm down`, then start the box with the other model. Each model has its own S3 copy. Both do not fit in GPU memory together, so sharing a box would mean a reload at every switch.

The launchers should ask the box which model it is running, so the choice is made only once. The box's proxy already allows the `/v1/models` request this needs.

## Keeping the stored models

Nothing deletes a finished model from S3 today. The only cleanup rule removes failed partial uploads after a day, and `workbench llm down` leaves the bucket alone. The bucket will also be set to survive if its AWS stack is deleted.

On DigitalOcean, `destroy-stack.sh` does delete the stored models. It is only for removing the whole setup.

## What needs to change

- [x] **One model setting:** replace the names hardcoded in `bin/workbench`, `infra/aws/lib/workbench-llm-stack.ts`, `tools/agents/local_llm.sh` and `infra/aws/ec2/setup-workbench.sh`.
- [x] **Launchers:** detect the running model. The EC2 workbench box saves a model name when it is created, so it must stop relying on that.
- [x] **Thinking level:** choose the default by model in `tools/agents/local_llm.sh`, and update the level list in `tools/agents/start_pi.sh`. Add levels to the OpenCode config so `Ctrl+T` can switch them during a session. Test `xhigh` before offering it, because [Ollama rejects it for some Qwen 4 builds](https://github.com/ollama/ollama/issues/20598).
- [x] **Working memory:** choose the default by model in `bin/workbench`. AWS needs `f16` for Qwen 4 and must keep `q8_0` for Qwen 3.8, whose working memory is much larger. DigitalOcean already uses `f16`.
- [x] **Disk:** raise `DISK_GIB` in `infra/aws/lib/workbench-llm-stack.ts`.
- [x] **Bucket:** keep it if the stack is deleted, in `infra/aws/lib/workbench-llm-cache-stack.ts`.
- [x] **Startup wait:** allow for a 37 GB first download in `bin/workbench`. It now warns after 10 minutes and mentions 17 GB.
- [x] **Docs:** update `docs/local-llm.md` and the AWS and DigitalOcean READMEs.

Ollama needs version 0.40.21 or newer. New boxes install the latest, so nothing changes there.

## What to check on a real box

- [x] The model runs on the GPU at 262K context. `ollama ps` showed `100% GPU`, with about 29 GB of the 46 GB in use.
- [x] A coding session works in Pi at `high` thinking, with no serious problems and good speed.
- [ ] A coding session works in OpenCode, including tool calls and switching the thinking level.
- [ ] Startup time is acceptable, both the first time and from the S3 copy.
- [ ] Starting with Qwen 3.8 still works, and the launchers detect it.

This can be tested from this branch before merging. The model, disk and memory settings are sent from the computer that runs `workbench llm up`.
