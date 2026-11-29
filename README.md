# Centralized Identity & Access Management Platform

A centralized identity management and authentication infrastructure integrating **OpenLDAP, FreeRADIUS, Ansible, Docker, Jenkins, and Kubernetes**.

Built with free and open-source technologies on **WSL2 Ubuntu 24.04**.

## Architecture

OpenLDAP acts as the single source of truth for users and groups, with all services integrating with the centralized directory.

```
flowchart TD
    LDAP["OpenLDAP<br/>Centralized Identity"]
    LDAP --> RADIUS["FreeRADIUS<br/>Network Authentication"]
    LDAP --> GUI["phpLDAPadmin<br/>LDAP Administration"]
    LDAP --> APP["Flask LDAP Manager<br/>Web Administration"]

    ANSIBLE["Ansible<br/>Infrastructure Automation"] --> LDAP
    JENKINS["Jenkins CI/CD"] --> DOCKER["Docker Image"]
    DOCKER --> HUB["Docker Hub"]
    HUB --> K8S["Minikube / Kubernetes"]
```

## Technology Stack

| Component              | Technologies                         |
| ---------------------- | ------------------------------------ |
| Identity Management    | OpenLDAP 2.6.10                      |
| Network Authentication | FreeRADIUS 3.2.5                     |
| LDAP Administration    | phpLDAPadmin                         |
| Web Application        | Flask, Python, HTML, CSS, JavaScript |
| Automation             | Ansible, Ansible Vault               |
| Security               | LDAPS, StartTLS, Private CA, UFW     |
| Containerization       | Docker                               |
| CI/CD                  | Jenkins LTS                          |
| Registry               | Docker Hub                           |
| Orchestration          | Kubernetes, Minikube                 |
| Database               | SQLite                               |

## Key Features

- Centralized user and group management.
- LDAP-based network authentication through FreeRADIUS.
- Web-based LDAP administration with Flask.
- User/group management, CSV import/export, audit logging and dashboard.
- Automated infrastructure deployment and recovery using Ansible.
- Secure configuration and secrets management.
- Non-root Docker container with health checks.
- Jenkins pipeline for automated testing and image building.
- Optional Docker Hub publishing.
- Kubernetes deployment with Secrets, ConfigMaps and health probes.

## Security & Design

- LDAP remains the single source of truth.
- Existing LDAP ACLs are preserved.
- The web application authenticates users using their own LDAP credentials.
- PAP authentication is performed over LDAPS.
- Secrets are managed through Ansible Vault and Jenkins Credentials.
- Docker containers run as a non-root user.

## CI/CD Pipeline

Jenkins automates the following stages:

```
Prepare
   ↓
Python Compile Check
   ↓
Docker Build
   ↓
Container Smoke Test
   ↓
Cleanup
   ↓
Optional Docker Hub Push
```

Published image: [hydroxide2/ldap-manager](https://hub.docker.com/r/hydroxide2/ldap-manager)

## Kubernetes Deployment

The application is deployed locally using Minikube with:

- Kubernetes Deployment and NodePort Service.
- Kubernetes Secret and ConfigMap.
- Readiness and liveness probes.
- LDAP connectivity through host alias configuration.

Access the application:

```
minikube service ldap-manager --url
```

## Environment

- Ubuntu 24.04 on WSL2
- Docker and Jenkins
- Minikube and kubectl
- Ansible

## Author

**Maha Marwani**

IT Student | Networks & Systems

Interests: DevOps, Cloud Computing, Infrastructure & Cybersecurity.

---

*An end-to-end project exploring centralized identity management, network authentication, infrastructure automation, CI/CD, containerization, and Kubernetes.*

Remove the published image linkRemove test-related pipeline wording
