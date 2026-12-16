# jenkins-cicdct-demo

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
