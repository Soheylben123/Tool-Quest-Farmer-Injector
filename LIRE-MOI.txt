ORBS - Discord Orb Farm
=======================

Ce que c'est
------------
Un injecteur Windows en PowerShell qui installe Vencord + le plugin
OrionQuests dans ton Discord installe :

  - accepte les quetes Discord qui paient en Orbs
  - les complete automatiquement (jeu, video, activite, achievement)
  - reclaim les recompenses
  - ne touche qu'aux quetes Orbs (reglage orb-only)

Les Orbs sont la monnaie de compte Discord : elles ne sortent que des quetes,
et le solde est tenu par les serveurs Discord. Aucun script client ne peut
crediter un solde. Ce build prend donc tout ce que ton compte a le droit de
reclamer, et le solde obtenu est reel : la boutique Orbs fonctionne
normalement, sans restriction. Le plafond est la somme des quetes Orbs
disponibles sur ton compte, pas "des millions".

Installation
------------
1. Double-clique INSTALL.cmd
2. Il ferme Discord, installe le moteur, patche les installations detectees
   (celle de Windows et la copie Discord posee a cote de ce dossier),
   puis rouvre Discord.
3. Dans un salon Discord :

     /orion status   -> solde Orbs + quetes en cours + ce qui reste a claim
     /orion start    -> relance le farm
     /orion stop     -> arret propre
     /orion pause    -> met une quete (ou toutes) en pause

Reglages poses automatiquement dans Vencord :
  OrionQuests active, auto-start, orb-only, auto-enroll, auto-claim.
L'auto-claim peut declencher un captcha ; si un claim echoue, le bouton
CLAIM reste disponible dans la page Quetes de Discord.

Mode rapide (FASTER.cmd)
------------------------
Ecrit les reglages de vitesse maximaux du moteur :

  videoConcurrency  100   toute la file video en parallele
  gameConcurrency     1   une quete jeu a la fois, credit plein
  playSessionTail     0   aucun maintien artificiel apres completion
  watchForEnrollments on  demarre des qu'une quete est acceptee

Ferme et relance Discord pour appliquer. Effet reel : la file entiere
avance en parallele. Une file de 10 quetes video passe d'environ 10 durees
a 1 duree. Le temps d'une quete, lui, est compte par Discord : 900 s
restent 900 s, aucun client ne compresse l'horloge du serveur. Et une quete
"stream seul" ou "achievement in-game" reste hors de portee.
Plus de parallelisme = plus d'appels simultanes ; l'auto-claim peut aussi
tomber sur un captcha selon le volume.

Nitro, badges et boutique Orbs
------------------------------
Aucun bot ne peut distribuer du Nitro ni un badge : ce sont des flags de
compte ecrits par Discord, pas des objets de serveur. Un bot qui promet ca
te demande ton token (ou un scan de login) - c'est le prix, pas un cadeau.

Ce qui existe vraiment est deja dans ton client : la boutique Orbs. Les
orbs ramassees par le farm paient :

  - credits Nitro 3 jours (Orbs Shop)
  - badge Orbs de profil (achat unique)
  - decorations d'avatar, effets de profil, plaques, cadres

Chemin : icone Discord en haut a gauche > onglet Shop (a droite de la liste
des serveurs) > Orbs Shop. Solde en haut a droite. Un item eligible affiche
son prix en Orbs ; Claim / Redeem debite et livre.

L'achat reste manuel : c'est le seul endroit ou un clic depense ton solde.
Le farm remplit, la boutique depense.

Quetes hors de portee
---------------------
Les quetes a objectif en jeu - du style "termine 3 missions dans Dune" -
ne sont pas simulables. La progression est ecrite par le jeu lui-meme
(SDK Discord du jeu, compte lie), pas par la presence Discord : un faux
processus affiche "joue a Dune", il ne valide aucune mission. Le moteur
les nomme puis les saute. Une fois les missions faites pour de vrai, le
claim se fait a la main dans la page Quetes (l'auto-claim ne couvre que
les taches que le moteur a lancees).

Captcha et messages de limite
-----------------------------
Le captcha de claim est un hCaptcha : le jeton est signe par hCaptcha et
verifie par Discord cote serveur. Aucun reglage client ne peut le "valider
tout seul" - il faut un solveur (2captcha, CapSolver...) avec une cle payante,
branche sur le chemin de claim. Sans cle, il n'y a pas de build qui marche.

Le message "rate limited" est le serveur qui dit stop. L'effacer de l'ecran
ne leve pas la limite : les requetes suivantes echouent pareil, et insister
finit en verrouillage de quetes. Le seul levier est de ne pas le declencher :
moins de claims simultanes (video 2, jeu 1) et des claims espaces.

Popup "He ho, mollo l'asticot"
------------------------------
C'est l'avis de slowmode : le serveur refuse tes messages pendant le delai.
NOMESSAGE.cmd ajoute un petit patch au renderer qui ferme le popup des
qu'il apparait. Il ne leve pas la limite : tes envois restent bloques
jusqu'a la fin du delai, le popup disparait juste de l'ecran.
Le patch est repose automatiquement a chaque INSTALL.cmd tant que le
marqueur %APPDATA%\Vencord\.orbs-noslowmode existe.

Fichiers touches
----------------
  %APPDATA%\Vencord\dist\                     moteur Vencord + OrionQuests
  %APPDATA%\Vencord\settings\settings.json    activation + reglages plugin
  <Discord>\app-X\resources\app.asar          chargeur (219 octets)
  <Discord>\app-X\resources\_app.asar         asar d'origine, intact
  <Discord>\app-X\resources\app.asar.orbs-backup   copie de securite

Desinstallation
---------------
Double-clique UNINSTALL.cmd.
Le script restaure app.asar depuis _app.asar, retire le moteur et l'ancien
dist s'il y en avait un. Discord revient a l'etat d'origine.

Mise a jour de Discord
----------------------
Une mise a jour Discord cree un nouveau dossier app-X non patche : le mod
disparait jusqu'au prochain INSTALL.cmd. Rien n'est casse, relance le script.

Depannage
---------
- /orion n'apparait pas : Ctrl+R dans Discord, puis Parametres > Vencord >
  Plugins > OrionQuests doit etre liste et active.
- "Hash du bundle invalide" : le zip de release a change. Reprends le script
  livre tel quel ; le hash est fige sur v4.11.6.
- Le farm ne demarre pas : /orion status donne la raison (quete non acceptee,
  deja faite, restriction de compte, achievement non autorise...).
- Verification manuelle du patch : app.asar doit faire ~219 octets,
  _app.asar doit faire ~4 Mo, et le dossier dist doit contenir patcher.js.

Risque compte
-------------
Discord sanctionne l'automatisation de quetes depuis avril 2026 : des
verrouillages de quetes d'environ 14 jours et un Account Standing ont ete
rapportes. C'est le prix de ce build.

Sources et licences
-------------------
Vencord        GPL-3.0-or-later   github.com/Vendicated/Vencord
OrionQuests    MIT                github.com/nyxxbit/discord-quest-completer
Bundle         orion-vencord-bundle-v4.11.6.zip
SHA-256        BCBD9FFD026E5324220FB273CE61046795C3E29A92F33239CB59B2100D1D689C
               (verifie a chaque installation)
