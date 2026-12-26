# Envoi SMTP de HollyBike

Le déploiement lit les cinq clés publiques de la ConfigMap facultative `chbrx-smtp-hollybike`. Sa création dépend de la validation des domaines dans la racine Terraform `smtp` de `chbrx-infrastructure`. Le backend continue à fonctionner sans service de messagerie tant que cette configuration est absente. Déployer la version qui accepte `SMTP_CA_PEM` avant d’activer le relais. Les pods relisent ces variables au démarrage.

Le label `smtp.chbrx.com/client=hollybike` autorise le port 2525 du service interne. Postfix accepte uniquement `noreply@hollybike.chbrx.com` pour ce client. Le serveur demande STARTTLS et le client vérifie le certificat avec l’autorité du relais. Les clés Scaleway restent sur le relais. Une installation autonome peut toujours fournir ses propres paramètres SMTP, avec authentification si nécessaire.

`PUBLIC_WEB_ORIGIN` définit le site qui affiche le formulaire de réinitialisation. En son absence, HollyBike utilise le domaine de l’API comme sur une installation autonome. La signature des invitations et l’émetteur des jetons conservent le domaine de l’API.

Valider le module avec `terraform test -filter=tests/smtp.tftest.hcl` depuis la racine Kubernetes initialisée. Le test `hollybike.api.MailTest` couvre les liens et le rejet d’un certificat invalide. Les scénarios Mailpit de `tools/e2e` couvrent l’invitation et le mot de passe oublié. En production, la réponse de `GET /api/smtp` indique si le service est configuré. Elle ne confirme pas la livraison.
