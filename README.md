# Task Manager

Gestionnaire de fenêtres gratuit et open source pour macOS 27 et plus, sur les Mac à puce Apple. Il montre toutes les fenêtres ouvertes et permet de passer de l'une à l'autre. L'interface est en français.

![Panneau ouvert au bord de l'écran](Captures/panneau.jpg)

- **Le bord du panneau** dépasse sur le côté de l'écran. Au survol, le panneau glisse avec toutes les fenêtres et leurs aperçus. Il se place à gauche ou à droite, et peut aussi rester une réglette d'icônes ou se cacher.
- **⌥Tab** ouvre le sélecteur. Relâcher ⌥ passe à la fenêtre choisie.
- **⌃⌥ + numéro** va directement à une fenêtre, **⌃⌥Espace** ouvre le panneau.
- **⌃⌥← ⌃⌥→ ⌃⌥↩** rangent la fenêtre active à gauche, à droite ou sur tout l'écran.
- **Plusieurs écrans** : une fenêtre d'un autre écran apparaît en réduction à côté du panneau, avec le nom de son écran, et un contour bleu la désigne là où elle est. Le pointeur la rejoint quand tu la choisis ; un réglage permet de l'éviter, ou de le faire aussi sur le même écran.
- L'icône de la barre des menus donne accès aux réglages : écran, côté, curseur, taille, teinte du verre, raccourcis, apps, autorisations.

![Sélecteur ⌥Tab](Captures/selecteur.jpg)

## Installer

1. Télécharge `Task-Manager.zip` dans la [dernière version](https://github.com/Rnj-t/task-manager-macos/releases/latest), ouvre-le, puis place l'app dans Applications.
2. Au premier lancement, macOS prévient qu'il ne peut pas vérifier l'app : elle n'est pas validée par Apple, ce qui demande un abonnement payant. Pour l'ouvrir quand même : Réglages Système, Confidentialité et sécurité, « Ouvrir quand même ». Tu peux aussi lire le code et la compiler toi-même.
3. L'app guide ensuite vers deux autorisations de macOS :
   - **contrôler les autres apps**, pour activer, réduire et ranger leurs fenêtres. Depuis macOS 27.3, elle se donne app par app. Sans elle, choisir une fenêtre active seulement son app ;
   - **enregistrer l'écran**, pour les aperçus. Sans elle, les icônes remplacent les aperçus et certains titres manquent.

Ensuite, l'app installe elle-même ses mises à jour quand elle ne sert pas. Cela se désactive dans Réglages, Général.

## Tes données

- Les aperçus et les titres des fenêtres servent seulement à l'affichage. Ils ne sont ni enregistrés ni envoyés.
- L'app enregistre ses réglages sur ton Mac, dont les apps ignorées et le nom de l'écran choisi.
- Sa seule connexion va vers GitHub, pour chercher et télécharger les mises à jour. Rien n'est envoyé sur toi ni sur tes fenêtres.
- Le journal `~/Library/Logs/Task Manager.log` raconte les mises à jour. Il ne contient aucun titre de fenêtre.

## Désinstaller

Réglages, Général, « Désinstaller… ». L'app va à la corbeille ; ses réglages, son journal et ses autorisations sont supprimés.

## Développer

- `Sources/Noyau` : la logique, sans interface. Testée par `swift test`, aussi sous Linux.
- `Sources/TaskManager` : l'app (AppKit).
- `./construire.sh` : compile et prépare `dist/Task Manager.app`. Une app compilée ainsi, sans le certificat des versions publiées, ne se met pas à jour toute seule.
- `ESSAIS=oui ./construire.sh` : prépare à part `dist/essais/Task Manager.app`, la même app avec les vérifications automatiques. Elles ne sont pas dans l'app publiée.
- `./essayer.sh` : essaie cette app sur une machine de GitHub, captures d'écran comprises.
- `Outils/icone.sh` : recompile l'icône du Finder après un changement dans `Ressources/Icone.icon` (demande Xcode).

L'app utilise quelques fonctions privées de macOS pour connaître les bureaux et reconnaître les fenêtres. Une mise à jour de macOS peut donc la gêner.

Chaque pull request est testée, compilée et essayée par GitHub. Chaque envoi sur `main` publie en plus une version numérotée, comme `v0.7.0-57`, que les apps installées récupèrent. Le nom de version se change dans `Ressources/Info.plist`, sans tiret.

**Signature.** Toutes les versions sont signées par le même certificat, gardé dans le secret GitHub `CERTIFICAT`. L'app refuse une mise à jour signée autrement, et macOS rattache les autorisations à ce certificat, à l'identifiant `local.task-manager` et à une version 0.9.1 ou plus (`Outils/signer.sh`) : ne changer ni l'un ni l'autre, et ne pas baisser cette version. Pour publier sa propre version : lancer une fois `Outils/creer-certificat.sh`, coller le résultat dans ce secret, et changer l'adresse du dépôt dans `Updater.swift`.

## Licence

[MIT](LICENSE)
