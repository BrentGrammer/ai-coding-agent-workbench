# Local LLM

Runs an open model instead of a hosted API. Works with `start-opencode`, `start-pi`, `start-kilo` and `start-qwen`. Two targets, one flag each:

- **Local host** — `--local-model`. Runs Ollama on macOS or Linux without cloud resources.
- **GPU box** — `--gpu-box`. Runs on AWS or DigitalOcean through Tailscale.

`--local-model` runs the model on the host. `--gpu-box` runs it on a remote GPU box. The hostname and port are built in, and the launcher asks the GPU box which model it is running, so there is nothing to type. Set `LOCAL_LLM_BASE_URL` or `LOCAL_LLM_MODEL` only if you want to override them.

- [Prerequisites](#prerequisites)
- [Run locally](#run-locally)
- [Run on an AWS GPU box](#run-on-an-aws-gpu-box)
- [Run on a DigitalOcean GPU box](#run-on-a-digitalocean-gpu-box)
- [Model settings](#model-settings)
- [Where each harness reads the model](#where-each-harness-reads-the-model)
- [Why port 11435](#why-port-11435)

## Prerequisites

- **macOS local:** Ollama, `python3`, `jq`, and `ollama pull qwen3.8:27b-mlx`.
- **Linux local:** Ollama, `python3`, `jq`, and `ollama pull qwen3.8:27b`. Install the appropriate CUDA or ROCm support for the host GPU, or use Ollama's CPU support.
- **AWS GPU:** CDK bootstrapped, [4 Spot and On-Demand G-family vCPUs](cloud-onetime-setup.md#5-gpu-quotas-local-llm-only), and an [ephemeral Tailscale key](cloud-onetime-setup.md#7-gpu-auth-key).
- **DigitalOcean GPU:** Terraform, `doctl`, and the [one-time secrets setup](../infra/digitalocean/README.md#one-time-setup).

## Run locally

```shell
start-opencode --local-model
start-pi --local-model
```

`--local-model` starts Ollama on loopback. It serves `qwen3.8:27b-mlx` on macOS and `qwen3.8:27b` on Linux. No `workbench llm` command or environment variables are needed.

Ollama and the proxy run on the host. A second run reuses them instead of starting more. To stop them:

```shell
stop-local-llm
```

It stops only what the launcher started and it deletes the logs and PID files in `~/.local/state/agent-workbench/`.

## Run on an AWS GPU box

```shell
# run the local model using the AWS hosted GPU box:
start-opencode --gpu-box
start-kilo --gpu-box
start-qwen --gpu-box
```

`workbench llm up` / `status` / `down` deploy, check, and destroy the GPU box.

### From a local host

1. `workbench llm up` # minutes, or over an hour the first time a model is downloaded
2. `workbench llm status` # confirm it is running
3. `start-opencode --gpu-box` # or start-pi --gpu-box
4. `workbench llm down` # when done

### From the EC2 workbench box

1. `workbench llm up` # on your local host — it is a CDK deploy
2. `workbench llm status` # confirm it is running
3. `start-workbench` # connect to the t4g box
4. `start-herdr pi ~/some-repo --gpu-box` # on the t4g box, or opencode
5. `workbench llm down` # back on your local host, when done

- Without Herdr: `start-pi ~/some-repo --gpu-box` or `start-opencode ~/some-repo --gpu-box`. The agent stops if you close the terminal.
- Pi and OpenCode only. start-herdr rejects --gpu-box for every other harness.

Both paths: --gpu-box sets the GPU box model as the default. Switch with /model and you are on the other provider that doesn't use the gpu box.

### Capacity and instance size

`workbench llm up` tries Spot capacity first, unless AWS scores it as unlikely to succeed. If AWS has no Spot capacity, the command clears the failed GPU stack and retries once with On-Demand capacity.

The default box is a `g6e.xlarge` (L40S, 48 GB VRAM) serving `qwen4:35b-a3b` with a 262,144-token context.

If `ollama ps` on the box shows less than `100% GPU`, the context is too large for the card. Go back to 131,072 on both sides:

```shell
WORKBENCH_LLM_CONTEXT_LENGTH=131072 workbench llm up
LOCAL_LLM_CONTEXT_LENGTH=131072 start-opencode --gpu-box
```

To run Qwen 3.8 instead, set the model when you start the box. The launchers detect it. To switch models, run `workbench llm down` first.

```shell
WORKBENCH_LLM_MODEL=qwen3.8:27b workbench llm up
```

Qwen 4 needs a 48 GB card. Qwen 3.8 defaults to a 131,072-token context, and can also run on a cheaper 24 GB card if you accept a much smaller one:

```shell
WORKBENCH_LLM_MODEL=qwen3.8:27b WORKBENCH_LLM_INSTANCE_TYPE=g6.xlarge WORKBENCH_LLM_CONTEXT_LENGTH=32768 workbench llm up
```

For Qwen 3.8, a 24 GB `g6.xlarge` caps near 48K context. Each model has its own copy in S3, kept until you delete it, so switching models or instance types does not download it again.

### Rebuilds and idle shutdown

A rebuilt box has new SSH host keys, so `ssh agent-llm` refuses to connect. Run `workbench llm trust-host` once after a rebuild.

The box terminates itself about 70 minutes after the last prompt, and again on a 12-hour fuse. Ollama holds the model for 59 minutes so prompts stay fast within a session, and the idle check adds 10 minutes after it unloads. An idle GPU is the expensive mistake here, so the box is built to disappear: `workbench llm up` rebuilds it from the S3 model cache, and clears the dead stack first if the last box terminated itself.

The Docker sandbox routes to the tailnet but cannot resolve MagicDNS names, so the launcher looks `agent-llm` up on the host and puts its Tailscale address in the URL.

## Run on a DigitalOcean GPU box

After the [one-time setup](../infra/digitalocean/README.md#one-time-setup):

```shell
WORKBENCH_LLM_PROVIDER=digitalocean workbench llm up
start-opencode --gpu-box
WORKBENCH_LLM_PROVIDER=digitalocean workbench llm down
```

It serves the same model at `agent-llm:11435`; the launcher needs no other changes.

## Model settings

Thinking starts at `high` for Qwen 4 and `medium` for Qwen 3.8. Set it before the launcher command to override:

```shell
LOCAL_LLM_REASONING_EFFORT=low start-opencode --gpu-box
```

Values: `none`, `low`, `medium`, `high`. Qwen 4 has no `medium`. Applies to `start-opencode` and `start-pi`. Change it in a session with `Ctrl+T` in OpenCode, `Shift+Tab` in pi, or `/effort` in Qwen Code. Pi starts with the thinking text hidden. Press `Ctrl+T` in pi to show it.

Qwen 4 tool calls can fail on Ollama, more often at higher thinking levels. If that happens, lower the level to `low` or `none`.

Thinking level reaches the model either way. Ollama's OpenAI-compatible route maps `reasoning_effort` onto its own `Think` field, so `none`, `low`, `medium` and `high` all land. Ollama turns thinking on by default when the field is absent. Its native `think` parameter does **not** work on this route — only `reasoning_effort` does.

The launchers tell each agent the context length: 262144 for Qwen 4 and 131072 for Qwen 3.8. If you start the box with a different `WORKBENCH_LLM_CONTEXT_LENGTH`, set `LOCAL_LLM_CONTEXT_LENGTH` to the same number when you start the agent. Otherwise Ollama may silently cut off long sessions.

## Where each harness reads the model

| Launcher | Config file written | Inside the sandbox |
|---|---|---|
| `start-opencode` | `/etc/opencode/opencode.json` | already the default, nothing to do |
| `start-qwen` | `~/.qwen/settings.json` | already the default, no `/auth` |
| `start-kilo` | `~/.config/kilo/kilo.jsonc` | already the default, no `/connect` |
| `start-pi` | `~/.pi/agent/models.json` and `settings.json` | already the default, no `/login` |

Both flags add a `local-llm` provider and make it the default model. Nothing else changes: an OpenAI or OpenRouter model picked with `/model` still goes to that provider, and still needs its own login. The GPU box serves one model and cannot forward requests to anyone else.

## Why port 11435

11435 is an inference-only proxy ([ollama_inference_proxy.py](../tools/llm/ollama_inference_proxy.py)). Ollama stays on loopback: its port 11434 can pull, create, and delete models. Never allowlist port 11434 for a sandbox. The launcher allowlists only `localhost:11435` and reaches it through `host.docker.internal`.

The proxy remains bound to `127.0.0.1` by default on macOS and Linux. If a host firewall prevents the sandbox from reaching it, set `WORKBENCH_LLM_PROXY_BIND` to the Docker gateway address, not `0.0.0.0`.
