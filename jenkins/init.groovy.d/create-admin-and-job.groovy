import hudson.security.FullControlOnceLoggedInAuthorizationStrategy
import hudson.security.HudsonPrivateSecurityRealm
import jenkins.model.Jenkins
import org.jenkinsci.plugins.scriptsecurity.scripts.ScriptApproval
import org.jenkinsci.plugins.scriptsecurity.scripts.languages.GroovyLanguage
import org.jenkinsci.plugins.workflow.cps.CpsFlowDefinition
import org.jenkinsci.plugins.workflow.job.WorkflowJob

def instance = Jenkins.instance

if (instance.getSecurityRealm() == null || !(instance.getSecurityRealm() instanceof HudsonPrivateSecurityRealm)) {
    def realm = new HudsonPrivateSecurityRealm(false)
    realm.createAccount("admin", "admin")
    instance.setSecurityRealm(realm)
    def strategy = new FullControlOnceLoggedInAuthorizationStrategy()
    strategy.setAllowAnonymousRead(false)
    instance.setAuthorizationStrategy(strategy)
    instance.save()
}

def old = instance.getItem("deploy-todo-app")
if (old != null) {
    old.delete()
}

def loadJob = { String jobName, String relativePath ->
    def jenkinsfile = new File(relativePath)
    if (!jenkinsfile.exists()) {
        return
    }
    def script = jenkinsfile.getText("UTF-8")
    ScriptApproval.get().preapprove(script, GroovyLanguage.get())
    def job = instance.getItem(jobName)
    if (job == null) {
        job = instance.createProject(WorkflowJob.class, jobName)
    }
    job.setDefinition(new CpsFlowDefinition(script, false))
    job.save()
}

loadJob("mern-todo-ci", "/workspace/jenkins/Jenkinsfile.ci")
loadJob("mern-todo-cd", "/workspace/jenkins/Jenkinsfile.cd")
