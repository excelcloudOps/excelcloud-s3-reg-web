#!/usr/bin/env bash
set -euo pipefail

: "${PROJECT_NAME:?PROJECT_NAME is required}"
: "${AWS_REGION:?AWS_REGION is required}"
: "${GITHUB_ORG:?GITHUB_ORG is required}"
: "${GITHUB_REPO:?GITHUB_REPO is required}"

ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
BUCKET_NAME="${PROJECT_NAME}-${ACCOUNT_ID}-${AWS_REGION}"
OAC_NAME="${PROJECT_NAME}-oac"
DISTRIBUTION_COMMENT="${PROJECT_NAME}-cloudfront"
ROLE_NAME="${PROJECT_NAME}-github-deploy-role"
POLICY_NAME="${PROJECT_NAME}-deploy-policy"
OIDC_URL="https://token.actions.githubusercontent.com"
OIDC_ARN="arn:aws:iam::${ACCOUNT_ID}:oidc-provider/token.actions.githubusercontent.com"

if ! aws s3api head-bucket --bucket "$BUCKET_NAME" 2>/dev/null; then
  if [[ "$AWS_REGION" == "us-east-1" ]]; then
    aws s3api create-bucket --bucket "$BUCKET_NAME" --region "$AWS_REGION"
  else
    aws s3api create-bucket --bucket "$BUCKET_NAME" --region "$AWS_REGION" \
      --create-bucket-configuration "LocationConstraint=$AWS_REGION"
  fi
fi

aws s3api put-public-access-block --bucket "$BUCKET_NAME" --public-access-block-configuration \
  BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
aws s3api put-bucket-encryption --bucket "$BUCKET_NAME" --server-side-encryption-configuration \
  '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"},"BucketKeyEnabled":true}]}'
aws s3api put-bucket-versioning --bucket "$BUCKET_NAME" --versioning-configuration Status=Enabled
aws s3api put-bucket-lifecycle-configuration --bucket "$BUCKET_NAME" --lifecycle-configuration \
  '{"Rules":[{"ID":"expire-old-noncurrent-versions","Status":"Enabled","Filter":{},"NoncurrentVersionExpiration":{"NoncurrentDays":30}}]}'

OAC_ID="$(aws cloudfront list-origin-access-controls --query "OriginAccessControlList.Items[?Name=='${OAC_NAME}'].Id | [0]" --output text)"
if [[ -z "$OAC_ID" || "$OAC_ID" == "None" ]]; then
  cat > /tmp/oac.json <<JSON
{"Name":"${OAC_NAME}","Description":"OAC for ${PROJECT_NAME}","SigningProtocol":"sigv4","SigningBehavior":"always","OriginAccessControlOriginType":"s3"}
JSON
  OAC_ID="$(aws cloudfront create-origin-access-control --origin-access-control-config file:///tmp/oac.json --query OriginAccessControl.Id --output text)"
fi

DISTRIBUTION_ID="$(aws cloudfront list-distributions --query "DistributionList.Items[?Comment=='${DISTRIBUTION_COMMENT}'].Id | [0]" --output text)"
if [[ -z "$DISTRIBUTION_ID" || "$DISTRIBUTION_ID" == "None" ]]; then
  cat > /tmp/distribution.json <<JSON
{
  "CallerReference":"${PROJECT_NAME}-$(date +%s)",
  "Comment":"${DISTRIBUTION_COMMENT}",
  "Enabled":true,
  "DefaultRootObject":"index.html",
  "Origins":{"Quantity":1,"Items":[{"Id":"s3-origin","DomainName":"${BUCKET_NAME}.s3.${AWS_REGION}.amazonaws.com","OriginAccessControlId":"${OAC_ID}","S3OriginConfig":{"OriginAccessIdentity":""}}]},
  "DefaultCacheBehavior":{"TargetOriginId":"s3-origin","ViewerProtocolPolicy":"redirect-to-https","AllowedMethods":{"Quantity":2,"Items":["GET","HEAD"],"CachedMethods":{"Quantity":2,"Items":["GET","HEAD"]}},"Compress":true,"CachePolicyId":"658327ea-f89d-4fab-a63d-7e88639e58f6"},
  "CustomErrorResponses":{"Quantity":2,"Items":[{"ErrorCode":403,"ResponsePagePath":"/index.html","ResponseCode":"200","ErrorCachingMinTTL":10},{"ErrorCode":404,"ResponsePagePath":"/index.html","ResponseCode":"200","ErrorCachingMinTTL":10}]},
  "PriceClass":"PriceClass_100",
  "HttpVersion":"http2and3",
  "IsIPV6Enabled":true
}
JSON
  DISTRIBUTION_ID="$(aws cloudfront create-distribution --distribution-config file:///tmp/distribution.json --query Distribution.Id --output text)"
fi

DISTRIBUTION_ARN="arn:aws:cloudfront::${ACCOUNT_ID}:distribution/${DISTRIBUTION_ID}"
cat > /tmp/bucket-policy.json <<JSON
{"Version":"2012-10-17","Statement":[{"Sid":"AllowCloudFrontRead","Effect":"Allow","Principal":{"Service":"cloudfront.amazonaws.com"},"Action":"s3:GetObject","Resource":"arn:aws:s3:::${BUCKET_NAME}/*","Condition":{"StringEquals":{"AWS:SourceArn":"${DISTRIBUTION_ARN}"}}}]}
JSON
aws s3api put-bucket-policy --bucket "$BUCKET_NAME" --policy file:///tmp/bucket-policy.json

if ! aws iam get-open-id-connect-provider --open-id-connect-provider-arn "$OIDC_ARN" >/dev/null 2>&1; then
  aws iam create-open-id-connect-provider --url "$OIDC_URL" --client-id-list sts.amazonaws.com \
    --thumbprint-list 6938fd4d98bab03faadb97b34396831e3780aea1 >/dev/null
fi

cat > /tmp/trust-policy.json <<JSON
{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Federated":"${OIDC_ARN}"},"Action":"sts:AssumeRoleWithWebIdentity","Condition":{"StringEquals":{"token.actions.githubusercontent.com:aud":"sts.amazonaws.com"},"StringLike":{"token.actions.githubusercontent.com:sub":["repo:${GITHUB_ORG}/${GITHUB_REPO}:ref:refs/heads/main","repo:${GITHUB_ORG}/${GITHUB_REPO}:environment:production"]}}}]}
JSON

if aws iam get-role --role-name "$ROLE_NAME" >/dev/null 2>&1; then
  aws iam update-assume-role-policy --role-name "$ROLE_NAME" --policy-document file:///tmp/trust-policy.json
else
  aws iam create-role --role-name "$ROLE_NAME" --assume-role-policy-document file:///tmp/trust-policy.json >/dev/null
fi

cat > /tmp/deploy-policy.json <<JSON
{"Version":"2012-10-17","Statement":[
  {"Effect":"Allow","Action":["s3:ListBucket","s3:GetBucketLocation"],"Resource":"arn:aws:s3:::${BUCKET_NAME}"},
  {"Effect":"Allow","Action":["s3:PutObject","s3:GetObject","s3:DeleteObject"],"Resource":"arn:aws:s3:::${BUCKET_NAME}/*"},
  {"Effect":"Allow","Action":["cloudfront:CreateInvalidation","cloudfront:GetInvalidation","cloudfront:GetDistribution"],"Resource":"${DISTRIBUTION_ARN}"}
]}
JSON
aws iam put-role-policy --role-name "$ROLE_NAME" --policy-name "$POLICY_NAME" --policy-document file:///tmp/deploy-policy.json

ROLE_ARN="arn:aws:iam::${ACCOUNT_ID}:role/${ROLE_NAME}"
DOMAIN_NAME="$(aws cloudfront get-distribution --id "$DISTRIBUTION_ID" --query Distribution.DomainName --output text)"

cat > bootstrap-outputs.env <<EOF_OUT
AWS_REGION=${AWS_REGION}
S3_BUCKET_NAME=${BUCKET_NAME}
CLOUDFRONT_DISTRIBUTION_ID=${DISTRIBUTION_ID}
CLOUDFRONT_DOMAIN_NAME=${DOMAIN_NAME}
AWS_DEPLOY_ROLE_ARN=${ROLE_ARN}
EOF_OUT
cat bootstrap-outputs.env
