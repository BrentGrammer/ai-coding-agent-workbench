# Workbench AWS Stack

`npm run deploy` deploys two stacks: `AgentWorkbenchTokenStack`, the Lambda function that mints short-lived GitHub App installation tokens, and `AgentWorkbenchEc2Stack`, the persistent EC2 workbench instance. Three more stacks deploy separately: the GPU box and its model cache with `workbench llm up`, and the [operator policy](#limited-operator-profile). The instance never holds the GitHub App private key — it can only invoke the token Lambda.

[AWS CDK (Cloud Development Kit)](https://github.com/aws/aws-cdk) is AWS's open source Infrastructure as Code tool for deploying and managing AWS resources.

> **IMPORTANT: This setup incurs AWS charges.**
>
> Review the [cost controls and billing caveat](./README.md#cost-controls) before deployment.

## Prerequisites

Create the GitHub App and the Tailscale auth key first, and store all three parameters below in AWS Systems Manager Parameter Store, in the region where the stack deploys. The steps are in [Cloud one-time setup](../../docs/cloud-onetime-setup.md). Before `workbench llm up`, also raise the [G-family GPU quotas](../../docs/cloud-onetime-setup.md#5-gpu-quotas-local-llm-only).

| Parameter                                    | Type           | Value                            |
| -------------------------------------------- | -------------- | -------------------------------- |
| `/coding-agent-workbench/github/app-id`      | `String`       | GitHub App ID                    |
| `/coding-agent-workbench/github/private-key` | `SecureString` | Complete PEM private key         |
| `/coding-agent-workbench/tailscale/auth-key` | `SecureString` | Signed Tailscale auth key        |

Only the token Lambda reads these parameters. The workbench host can only invoke that function, which returns a one-hour token scoped to one repository — the host never sees the private key. Tokens expire after one hour and refresh automatically on later Git operations.

Set `ALLOWED_REPOSITORIES` to restrict which repositories can receive tokens:

```shell
export ALLOWED_REPOSITORIES=owner/repo-one,owner/repo-two
npm run deploy
```

## Deploy the stack

```shell
cd infra/aws
npm ci --ignore-scripts
```

If this account and region have not been bootstrapped for CDK, run this once before deployment:

```shell
npx cdk bootstrap
```

Then deploy:

```shell
npm run deploy
```

Forked repositories: pass `repoUrl` so the instance clones your fork instead of the upstream repo:

```shell
npx cdk deploy AgentWorkbenchTokenStack AgentWorkbenchEc2Stack \
  -c repoUrl=https://github.com/<you>/ai-coding-agent-workbench.git
```

Do not use `--all`. It also creates the GPU box, which bills until it is destroyed.

## Rebuild and Tailscale

The instance boots with no inbound ports and joins the tailnet with the auth key in Parameter Store. A plain deploy keeps the box's Ubuntu image, so it never replaces the box by surprise. For a new box, follow **New box** under [Deploy](../../README.md#deploy).

## Limited operator profile

Sign in with IAM Identity Center (SSO), so no access keys live on your laptop. `AgentWorkbenchOperatorStack` makes the `agent-workbench-operator` policy, which can start, stop, reach, update, and deploy the workbench. Deploy it once with an admin profile:

```shell
npm run deploy:operator -- --profile <admin-profile>
```

Then in the AWS console:

1. IAM Identity Center: **Enable**, with AWS Organizations. This makes an organization with your account as its management account. Keep it in one region and use the AWS owned key for encryption. Extra regions force a customer managed KMS key, which costs money and locks you out if it is ever disabled.
2. Settings, Authentication: require MFA every time a user signs in. Optionally shorten the session duration from 8 hours.
3. Users: add a new Identity Center user for yourself. Identity Center keeps its own users, separate from IAM users and root. Name it and give it only this permission set. Accept the invite, set a password, and register an MFA device.
4. Permission sets: create a custom set named `AgentWorkbenchOperator`. Attach the customer managed policy `agent-workbench-operator` and set the session duration to 1 hour.
5. AWS accounts: select your account and assign your user.

On your laptop, run `aws configure sso` and answer:

| Prompt                  | Answer                                                                                 |
| ----------------------- | -------------------------------------------------------------------------------------- |
| SSO session name        | `agent-workbench`, a label for the sign-in settings                                    |
| SSO start URL           | the IPv4-only AWS access portal URL in Identity Center settings, not the Issuer URL    |
| SSO region              | the region Identity Center runs in                                                     |
| SSO registration scopes | press Enter for the default                                                            |
| (browser opens)         | sign in as the user you created and approve                                      |
| Account and role        | your account and `AgentWorkbenchOperator`                                              |
| Default client region   | the region the workbench runs in                                                       |
| Output format           | `json`                                                                                 |
| Profile name            | `default`, so `aws`, `cdk`, and `workbench` use it without `--profile` or `AWS_PROFILE` |

Sign in with `aws sso login` and sign out with `workbench aws-logout`.

## Maintenance

- Monthly: bump the tool version pins in `ec2/setup-workbench.sh` and the matching pins in `tools/agents`, then run `workbench ec2 update`. Use releases that are at least one week old, unless a newer one fixes a vulnerability.
- Quarterly: run `workbench ec2 rebuild` to get a fresh, fully patched AMI.
- CDK: `npm install --save-exact --ignore-scripts aws-cdk-lib@latest constructs@latest && npm install --save-dev --save-exact --ignore-scripts aws-cdk@latest`, then run `npm run typecheck && npm test && npm run diff`.

## Cost controls

This section is a convenience checklist, not authoritative billing guidance and could contain incorrect information. Verify current pricing, limits, and billable resources in the official AWS documentation and the AWS billing console before relying on it.

Also recommended: create an AWS Budget in the Billing console with an alert threshold so you are notified if spend exceeds a chosen amount.

- No new VPC, NAT gateway, load balancer, EFS, database, or dashboard is created. The instance uses the default VPC.
- One Lambda function (GitHub token minting, 256 MB, 15 s timeout) runs only when Git requests a credential — a few short invocations per session. Its log group keeps logs for one week.
- One t4g.large instance bills only while running. Two mechanisms stop it when idle: an on-box timer (15 minutes with no client) and a CloudWatch alarm (CPU under 5% for 6 hours). A stopped instance bills only its 30 GB disk.
- The public IPv4 address bills hourly while the instance runs.
- The GPU box bills only while it exists. `workbench llm down` stops the cost.
- AWS scores Spot capacity from 1 to 10. `workbench llm up` uses On-Demand when the score is under 7, because Spot would likely fail. Check the score first:

```shell
aws ec2 get-spot-placement-scores --instance-types g6e.xlarge \
  --target-capacity 1 --target-capacity-unit-type units \
  --region-names us-west-2 --query 'SpotPlacementScores[0].Score' --output text
```

## GPU box configuration

The GPU box defaults to `qwen4:35b-a3b` on a `g6e.xlarge` (L40S, 48 GB VRAM) with a 262,144-token context. No settings are needed. To change the model, card or context, see [Capacity and instance size](../../docs/local-llm.md#capacity-and-instance-size).

For a direct `cdk deploy`, pass `-c llmModel=... -c llmInstanceType=... -c llmContextLength=...` instead.

## GPU box checks

`workbench llm status` gives the instance ID and state.

Is it serving?

```shell
curl -s http://agent-llm:11435/v1/models
```

`data: null` means Ollama is up but the model is not loaded yet. A first-ever boot pulls 37 GB from the registry and uploads it to the S3 cache, which can take over an hour. Later boots restore from the cache, which is much faster.

Read the setup log. A rebuilt box has new host keys, so trust it first:

```shell
workbench llm trust-host
ssh ubuntu@agent-llm 'sudo cat /var/log/cloud-init-output.log'
```

Wait for `== Done. Serving qwen4:35b-a3b`.

If ssh or curl hangs, a dead node still holds the name and the live box joined as `agent-llm-1`:

```shell
tailscale status | grep agent-llm
```

Use the online node's address. Tailscale reaps the dead one in about 30 minutes.

Cache contents:

```shell
aws s3 ls s3://$(aws cloudformation describe-stacks \
  --stack-name AgentWorkbenchLlmCacheStack \
  --query 'Stacks[0].Outputs[?OutputKey==`BucketName`].OutputValue' \
  --output text)/qwen4:35b-a3b/ --summarize --human-readable | tail -3
```

The `_COMPLETE` key is written last. Without it the next boot pulls from the registry again.
