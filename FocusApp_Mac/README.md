# FocusControl Mac

Contrôle du temps d'utilisation des applications sur macOS 11 Big Sur et versions ultérieures, Mac Intel. Données locales, sans compte ni connexion réseau.

## Compiler
1. Installer les Command Line Tools : `xcode-select --install` (ou utiliser Xcode 13.x).
2. Depuis ce dossier : `./build.sh`
3. Lancer : `open build/FocusControl.app`. Au premier lancement, utiliser clic droit > Ouvrir si Gatekeeper le demande et autoriser les notifications.

## Fonctionnalités
- Limite des dernières 24 heures et limite de session indépendantes par application (0 = illimité).
- La limite des 24 heures est glissante : chaque seconde d'utilisation sort du calcul 24 heures après son enregistrement.
- Session = temps cumulé au premier plan ; elle est réinitialisée après N minutes d'absence de l'application (réglable, 5 min par défaut).
- Les compteurs de session et les données de suivi sont sauvegardés localement et restaurés au redémarrage.
- Avertissements au franchissement des paliers de 5 minutes, puis de chaque minute sous 5 minutes ; compte à rebours flottant sous 10 minutes.
- À l'expiration d'une limite, FocusControl tente de réduire dans le Dock la fenêtre active de l'application concernée, sans quitter son processus ; cette fonction nécessite l'autorisation Accessibilité de macOS. Un délai de grâce réglable est appliqué à chaque réouverture.
- Après épuisement d'une limite de session, blocage temporaire réglable (5 minutes par défaut) ; le compteur de session repart ensuite de zéro.
- Tableau de bord et sélection des applications avec recherche et actualisation.

## Données
`~/Library/Application Support/FocusControl/config.json`

## Autorisations
- Pour réduire automatiquement la fenêtre d'une autre application dans le Dock, autoriser FocusControl dans Réglages Système > Confidentialité et sécurité > Accessibilité. Sans cette autorisation, macOS peut refuser l'action.

## Limites techniques
- Le blocage n'est pas inviolable : macOS ne permet pas à une application ordinaire d'empêcher absolument la fermeture de FocusControl ou tout contournement.
- Le temps est compté lorsque l'application surveillée est au premier plan, même sans activité clavier/souris.
- Les notifications dépendent des autorisations et réglages de macOS.
- Les applications sont recherchées dans les dossiers Applications usuels et les dossiers système associés ; les apps protégées ou non accessibles peuvent ne pas être listées.
- La compilation et le comportement doivent encore être vérifiés sur un Mac Intel sous macOS Big Sur.
