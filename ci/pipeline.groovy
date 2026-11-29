// Phase 14 — Jenkins CI pipeline for the LDAP Manager app.
// Loaded by the Jenkins job from /workspace/ci/pipeline.groovy (scripted pipeline).
// Uses the host Docker daemon through the mounted docker.sock.

// /workspace is the project mount inside the Jenkins container, so the same
// pipeline works on WSL and on a real Ubuntu VM without host-specific paths.
def project = '/workspace'
def image = "ldap-manager:ci-${env.BUILD_NUMBER}"
def smoke = 'ldap-manager-ci-smoke'

node {
  stage('Prepare') {
    sh "echo 'LDAP Manager CI build #${env.BUILD_NUMBER}'"
    sh "test -f '${project}/app/Dockerfile' && echo 'Source tree found'"
  }

  stage('Static checks') {
    sh "docker build --network=host -f '${project}/ci/Dockerfile.check' -t ldap-manager-check:${env.BUILD_NUMBER} '${project}'"
  }

  stage('Build image') {
    sh "docker build --network=host -t ${image} '${project}/app'"
  }

  stage('Container smoke test') {
    sh "docker rm -f ${smoke} >/dev/null 2>&1 || true"
    sh """docker run -d --name ${smoke} --add-host ldap.example.com:172.17.0.1 -v /etc/ssl/certs/ldap-ca.crt:/etc/ssl/certs/ldap-ca.crt:ro -e SECRET_KEY=ci-test-secret -e APP_ADMIN_DNS=cn=admin,dc=example,dc=com -p 5002:5000 ${image}"""
    sh '''for i in $(seq 1 30); do docker exec ldap-manager-ci-smoke python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:5000/health',timeout=2)" >/dev/null 2>&1 && break; sleep 1; done'''
    sh '''docker exec ldap-manager-ci-smoke python -c "import urllib.request,json,sys; d=json.loads(urllib.request.urlopen('http://127.0.0.1:5000/health',timeout=3).read()); sys.exit(0 if d.get('status')=='ok' else 1)"'''
  }

  // Phase 15 — publishing is opt-in until Docker Hub credentials are configured.
  stage('Docker Hub publish') {
    if (params.PUSH_TO_DOCKERHUB) {
      withEnv(["IMAGE_NAME=${image}"]) {
        withCredentials([usernamePassword(credentialsId: 'dockerhub-credentials', usernameVariable: 'DH_USER', passwordVariable: 'DH_TOKEN')]) {
          sh '''set -e
echo "$DH_TOKEN" | docker login -u "$DH_USER" --password-stdin
docker tag "$IMAGE_NAME" "$DH_USER/ldap-manager:$BUILD_NUMBER"
docker push "$DH_USER/ldap-manager:$BUILD_NUMBER"
docker tag "$IMAGE_NAME" "$DH_USER/ldap-manager:latest"
docker push "$DH_USER/ldap-manager:latest"
docker logout'''
        }
      }
    } else {
      echo 'Docker Hub push skipped (PUSH_TO_DOCKERHUB=false)'
    }
  }

  stage('Cleanup') {
    sh "docker rm -f ${smoke} >/dev/null 2>&1 || true"
    sh "echo 'CI build ${env.BUILD_NUMBER} completed'"
  }
}
