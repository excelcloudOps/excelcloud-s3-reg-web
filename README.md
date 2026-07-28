# ExcelCloud Registration Website — GitHub Actions, Nexus, S3, CloudFront, Slack

This repository provides an end-to-end three-pipeline demonstration:

1. **Bootstrap AWS:** creates a private S3 bucket, CloudFront distribution with Origin Access Control, bucket policy, GitHub OIDC provider, and a least-privilege deployment role.
2. **Build, scan, and publish:** validates and tests the two-page static site, runs secret/dependency/filesystem security scans, builds a versioned ZIP, generates a checksum and SBOM, and publishes everything to a Nexus Raw hosted repository.
3. **Deploy from Nexus:** downloads the exact immutable artifact from Nexus, verifies its SHA-256 checksum, assumes an AWS role through GitHub OIDC, deploys to S3, invalidates CloudFront, and sends a Slack result notification.

## Architecture

```text
Commit to main
     |
     v
GitHub Actions: validate, test, scan, build
     |
     v
Nexus Raw repository: ZIP + SHA-256 + SBOM
     |
     v
GitHub Actions deploy workflow
     |
     +--> OIDC --> AWS IAM role
     |
     v
Private S3 bucket --> CloudFront OAC --> HTTPS website
     |
     v
Slack success/failure notification
```

## Website pages

- `website/index.html` — program information and registration form.
- `website/confirmation.html` — registration confirmation.

The static demo stores a submitted registration in `sessionStorage` only long enough to show the confirmation page. To persist real registrations, set the `registration-endpoint` meta tag in `website/index.html` to an HTTPS API such as API Gateway/Lambda or Google Apps Script. Do not put database or AWS credentials in browser JavaScript.

## Prerequisites

- GitHub repository with Actions enabled.
- AWS account and a temporary bootstrap IAM principal permitted to create S3, CloudFront, IAM roles/policies, and an OIDC provider.
- Nexus Repository with a **Raw hosted** repository named `raw-releases`.
- Nexus CI user with read/write access to that Raw repository.
- Slack app with an incoming webhook.

## GitHub secrets

Create these under **Settings → Secrets and variables → Actions**:

| Secret | Purpose |
|---|---|
| `AWS_BOOTSTRAP_ACCESS_KEY_ID` | Temporary credentials for pipeline 01 only |
| `AWS_BOOTSTRAP_SECRET_ACCESS_KEY` | Temporary credentials for pipeline 01 only |
| `GH_ADMIN_TOKEN` | Optional fine-grained token able to update Actions variables |
| `NEXUS_URL` | Nexus base URL, such as `https://nexus.example.com` |
| `NEXUS_USERNAME` | Nexus CI account |
| `NEXUS_PASSWORD` | Nexus password or supported user token |
| `SLACK_WEBHOOK_URL` | Slack incoming webhook URL |

Delete the two AWS bootstrap secrets after pipeline 01 succeeds. Pipelines 02 and 03 do not use long-lived AWS access keys.

## GitHub variables

Pipeline 01 automatically creates these when `GH_ADMIN_TOKEN` is supplied:

- `AWS_REGION`
- `S3_BUCKET_NAME`
- `CLOUDFRONT_DISTRIBUTION_ID`
- `CLOUDFRONT_DOMAIN_NAME`
- `AWS_DEPLOY_ROLE_ARN`

Create this manually if your Nexus repository has a different name:

- `NEXUS_RAW_REPOSITORY=raw-releases`

If `GH_ADMIN_TOKEN` is not supplied, download the `aws-bootstrap-outputs` artifact and create the variables manually.

## First deployment

1. Push this repository to GitHub.
2. Add the required secrets.
3. Run **01 Bootstrap AWS Infrastructure** manually. Enter the GitHub owner and repository exactly.
4. Confirm the Actions variables were created.
5. Delete the temporary AWS bootstrap secrets.
6. Commit a change under `website/` and push to `main`.
7. Pipeline 02 builds, scans, packages, and publishes version `1.0.<run-number>` to Nexus.
8. Pipeline 03 starts after pipeline 02 succeeds, pulls that exact version from Nexus, verifies it, and deploys it.
9. Open the CloudFront URL shown in the deployment summary.

## Nexus layout

```text
raw-releases/
└── excelcloud-registration-site/
    └── 1.0.15/
        ├── excelcloud-registration-site-1.0.15-a1b2c3d.zip
        ├── excelcloud-registration-site-1.0.15-a1b2c3d.zip.sha256
        └── sbom.cdx.json
```

## Security controls demonstrated

- Private S3 bucket with all public access blocked.
- CloudFront Origin Access Control instead of a public S3 website endpoint.
- GitHub OIDC and short-lived AWS credentials for deployment.
- Least-privilege AWS deployment policy scoped to one bucket and one distribution.
- Git history secret scanning with Gitleaks.
- Dependency audit with `npm audit`.
- Static site validation and tests.
- Trivy filesystem scanning.
- Versioned immutable release archive.
- SHA-256 generation and verification before publication and deployment.
- SBOM generation.
- Nexus publication only after all checks pass.
- Production environment gate and deployment concurrency.

## Local development

```bash
npm ci
npm run validate
npm test
npm run build
python3 -m http.server 8080 --directory dist
```

Open `http://localhost:8080`.

## Cleanup

CloudFront distributions must be disabled before deletion. For a class demo, clean up in this order:

1. Empty all S3 object versions and delete markers.
2. Disable and delete the CloudFront distribution.
3. Delete the Origin Access Control.
4. Delete the S3 bucket.
5. Delete the IAM inline policy and role.
6. Delete the GitHub OIDC provider only when no other repositories use it.

The bootstrap workflow is idempotent for the named resources, but it is intentionally separate from destructive cleanup.
