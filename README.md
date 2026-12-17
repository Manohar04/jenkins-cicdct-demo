# jenkins-cicdct-demo

## Local observability, code quality, and artifact repository

The application and Prometheus are already deployed. Start Grafana, SonarQube,
its PostgreSQL database, and the local Nexus Repository Community Edition with
the existing monitoring network:

```powershell
if (-not (Test-Path .env)) { Copy-Item .env.example .env }
# Set unique local passwords in .env before starting services.
docker compose -f docker-compose.monitoring.yml up -d
```

Services:

| Service | URL | Notes |
|---|---|---|
| Grafana | `http://127.0.0.1:3000` | Admin user/password are in `.env`; Prometheus datasource and application dashboard are provisioned. |
| SonarQube | `http://127.0.0.1:9000` | First login is `admin` / `admin`; change the password immediately. |
| Nexus | `http://127.0.0.1:8081` | Initial admin password is in the `jenkins-cicdct-nexus` container at `/nexus-data/admin.password`. |
| Nexus Docker registry | `localhost:5001` | The setup script configures the hosted Docker repository on this port. |

Before running the Nexus setup, complete the Community Edition EULA in the
Nexus administrator onboarding wizard. The Docker registry returns HTTP 403
until the EULA is accepted; the setup script does not accept legal terms.
After Nexus and SonarQube report ready, configure the local repository and
security gate:

```powershell
.\scripts\configure-nexus.ps1
.\scripts\configure-sonarqube.ps1
```

The Nexus script creates a hosted Docker repository on port `5001`, activates
the Docker Bearer Token Realm, and creates a least-privilege CI account. Its
password is in the ignored local `.env` file. Add username `jenkins-ci` and
that password to Jenkins as
`nexus-docker-credentials`.

The SonarQube script rotates the initial admin password, creates the project
and `DevSecOps Security Gate`, assigns the gate to this project, and creates a
least-privilege analysis account. Add `SONAR_JENKINS_TOKEN` from `.env` to
Jenkins as Secret Text credential `sonarqube-token`. The gate fails on new
bugs, vulnerabilities, security-rating regressions, or unreviewed hotspots.
The project links to its GitHub repository and Jenkins job through
`sonar-project.properties`. SonarQube's GitHub ALM binding and pull-request
decoration additionally require a GitHub App (app ID, client ID/secret, private
key, and webhook secret); a Jenkins checkout token alone cannot configure that
binding. GitHub must also be able to reach the SonarQube server for callbacks.

The CI job selects exactly one microservice (`gateway`, `user`, `product`, or
`order`). It runs Gitleaks, Semgrep, Trivy filesystem and image scans, unit
tests with coverage, and the SonarQube gate before building and pushing the
versioned image and `latest` tag to Nexus. Reports are archived in Jenkins.
Configure the CI job to use `jenkins/Jenkinsfile-CI`; its parameter definitions
are applied when the Jenkinsfile is loaded.

## Local checks

Install the development dependencies and run the test suite:

```powershell
python -m pip install -r app/requirements-dev.txt
python -m pytest tests -q
```

The runtime images install only `app/requirements.txt` and run as a non-root
user. Prometheus request-rate, 5xx-rate, and latency panels are provisioned in
Grafana from `monitoring/dashboards/application-health.json`.

## Jenkins stage view

Each pipeline operation is an explicit, individually named Declarative Pipeline
stage in `jenkins/Jenkinsfile-*`. Jenkins administrators must install the
**Pipeline: Stage View** plugin for the classic Jenkins UI to render the
per-build stage graph; without it, Jenkins still runs the stages but does not
show the stage visualization.
jenkins-cicdct-demo
