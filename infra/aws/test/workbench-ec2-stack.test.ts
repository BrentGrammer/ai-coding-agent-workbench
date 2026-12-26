import assert from "node:assert/strict";
import { test } from "node:test";
import * as cdk from "aws-cdk-lib/core";
import { Template } from "aws-cdk-lib/assertions";
import { WorkbenchEc2Stack } from "../lib/workbench-ec2-stack.ts";
import { WorkbenchTokenStack } from "../lib/workbench-token-stack.ts";

interface PolicyStatement {
  Effect: string;
  Action: string | string[];
  Resource?: unknown;
  NotResource?: unknown;
}

const account = "111111111111";
const region = "us-west-2";
const vpcContextKey =
  `vpc-provider:account=${account}:filter.isDefault=true:` +
  `region=${region}:returnAsymmetricSubnets=true`;
const amiContextKey =
  `ssm:account=${account}:parameterName=/aws/service/canonical/ubuntu/server/24.04/stable/current/arm64/hvm/ebs-gp3/ami-id:` +
  `region=${region}`;

const tailscaleAuthKeyArn = {
  "Fn::Join": [
    "",
    [
      "arn:",
      { Ref: "AWS::Partition" },
      `:ssm:${region}:${account}:parameter/coding-agent-workbench/tailscale/auth-key`,
    ],
  ],
};

function synthesize(): Template {
  const app = new cdk.App({
    context: {
      [vpcContextKey]: {
        vpcId: "vpc-00000000",
        vpcCidrBlock: "172.31.0.0/16",
        ownerAccountId: account,
        availabilityZones: [],
        subnetGroups: [
          {
            name: "Public",
            type: "Public",
            subnets: [
              {
                subnetId: "subnet-0000000a",
                cidr: "172.31.0.0/24",
                availabilityZone: `${region}a`,
                routeTableId: "rtb-00000000",
              },
            ],
          },
        ],
      },
      [amiContextKey]: "ami-00000000000000000",
    },
  });

  const tokenStack = new WorkbenchTokenStack(app, "Token", {
    env: { account, region },
  });
  const stack = new WorkbenchEc2Stack(app, "Ec2", {
    env: { account, region },
    githubTokenFunction: tokenStack.githubTokenFunction,
  });
  return Template.fromStack(stack);
}

const template = synthesize();

function roleManagedPolicies(): unknown[] {
  const [role] = Object.values(template.findResources("AWS::IAM::Role"));
  return (role.Properties.ManagedPolicyArns as unknown[]) ?? [];
}

function rolePolicyStatements(): PolicyStatement[] {
  return Object.values(template.findResources("AWS::IAM::Policy")).flatMap(
    (policy) => policy.Properties.PolicyDocument.Statement as PolicyStatement[],
  );
}

function actionsOf(statement: PolicyStatement): string[] {
  return [statement.Action].flat();
}

test("the dev box does not attach the broad AWS managed SSM policy", () => {
  assert.deepEqual(roleManagedPolicies(), []);
});

test("the dev box can only read its own Tailscale auth key from Parameter Store", () => {
  const parameterAllowStatements = rolePolicyStatements().filter(
    (statement) =>
      statement.Effect === "Allow" &&
      actionsOf(statement).some(
        (action) =>
          action.startsWith("ssm:GetParameter") ||
          action === "ssm:DescribeParameters",
      ),
  );

  assert.equal(parameterAllowStatements.length, 1);
  assert.deepEqual(actionsOf(parameterAllowStatements[0]), ["ssm:GetParameter"]);
  assert.deepEqual([parameterAllowStatements[0].Resource].flat(), [
    tailscaleAuthKeyArn,
  ]);
});

test("the dev box is explicitly denied from reading any other Parameter Store secret", () => {
  const denyStatements = rolePolicyStatements().filter(
    (statement) => statement.Effect === "Deny",
  );

  assert.equal(denyStatements.length, 1);
  assert.deepEqual(actionsOf(denyStatements[0]), [
    "ssm:GetParameter",
    "ssm:GetParameters",
    "ssm:GetParametersByPath",
    "ssm:GetParameterHistory",
    "ssm:DescribeParameters",
  ]);
  assert.deepEqual([denyStatements[0].NotResource].flat(), [
    tailscaleAuthKeyArn,
  ]);
});

test("the dev box keeps the minimal SSM permissions for sessions and remote commands", () => {
  const allowedActions = rolePolicyStatements()
    .filter((statement) => statement.Effect === "Allow")
    .flatMap(actionsOf);

  for (const requiredAction of [
    "ssm:UpdateInstanceInformation",
    "ssmmessages:CreateControlChannel",
    "ssmmessages:CreateDataChannel",
    "ssmmessages:OpenControlChannel",
    "ssmmessages:OpenDataChannel",
    "ec2messages:AcknowledgeMessage",
    "ec2messages:DeleteMessage",
    "ec2messages:FailMessage",
    "ec2messages:GetEndpoint",
    "ec2messages:GetMessages",
    "ec2messages:SendReply",
  ]) {
    assert.ok(
      allowedActions.includes(requiredAction),
      `Missing required SSM action ${requiredAction}`,
    );
  }
});
