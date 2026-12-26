import * as cdk from "aws-cdk-lib/core";
import * as iam from "aws-cdk-lib/aws-iam";

// Avoid AmazonSSMManagedInstanceCore because it grants ssm:GetParameter* on "*".
// These actions cover SSM heartbeats, Session Manager, and Run Command only.
const MINIMAL_SSM_INSTANCE_ACTIONS = [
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
];

const PARAMETER_STORE_READ_ACTIONS = [
  "ssm:GetParameter",
  "ssm:GetParameters",
  "ssm:GetParametersByPath",
  "ssm:GetParameterHistory",
  "ssm:DescribeParameters",
];

export function grantMinimalSsmAccess(
  stack: cdk.Stack,
  role: iam.IRole,
  allowedParameterName: string,
): void {
  const allowedParameterArn = stack.formatArn({
    service: "ssm",
    resource: "parameter",
    resourceName: allowedParameterName.replace(/^\//, ""),
  });

  role.addToPrincipalPolicy(
    new iam.PolicyStatement({
      actions: MINIMAL_SSM_INSTANCE_ACTIONS,
      resources: ["*"],
    }),
  );

  role.addToPrincipalPolicy(
    new iam.PolicyStatement({
      actions: ["ssm:GetParameter"],
      resources: [allowedParameterArn],
    }),
  );

  // Explicit deny blocks other secrets even if another policy is attached later.
  role.addToPrincipalPolicy(
    new iam.PolicyStatement({
      effect: iam.Effect.DENY,
      actions: PARAMETER_STORE_READ_ACTIONS,
      notResources: [allowedParameterArn],
    }),
  );
}
