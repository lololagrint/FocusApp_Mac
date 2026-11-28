# FocusControl Mac

Contrôle du temps d'utilisation des applications (macOS 11 Big Sur, Mac Intel). Local, sans compte ni réseau.

## Compiler
1. `xcode-select --install` (Command Line Tools), ou Xcode 13.x.
2. `./build.sh`
3. `open build/FocusControl.app` (au premier lancement : clic droit > Ouvrir si Gatekeeper proteste ; accepter les notifications).

## Règles implémentées
- Limite journalière et limite de session par app (0 = illimité).
- Session = temps cumulé au premier plan ; elle repart à zéro après N min d'absence de l'app (réglable, 5 par défaut).
- Avertissements : toutes les 5 min, puis chaque minute sous 5 min (notification + bip) ; compte à rebours flottant sous 10 min.
- Blocage : fenêtre au premier plan + masquage de l'app bloquée. Réouverture = 10 s de grâce, puis la fenêtre revient.
- Données : ~/Library/Application Support/FocusControl/config.json

## Limites connues
- Blocage dissuasif : quitter FocusControl le désactive.
- Le temps compte tant que l'app est au premier plan, même sans activité (pas de détection d'inactivité).
- Les temps de session ne sont pas conservés si FocusControl est relancé.
