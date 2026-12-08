# argocd.tf
resource "helm_release" "argocd" {
  name             = "argocd"
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = var.argocd_chart_version
  namespace        = "argocd"
  create_namespace = true
  wait             = true
  timeout          = 900

  values = [yamlencode({
    dex           = { enabled = false } # no SSO in staging; saves a pod
    notifications = { enabled = false }
  })]

  depends_on = [helm_release.lbc]
}