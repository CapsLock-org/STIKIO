# Stikio : mise en production (Google Play)

État au 11 décembre 2026.

## Déjà prêt

- **Signature** : le build release est signé avec la clé d'envoi (`android/upload-keystore.p12`, alias `upload`, certificat SHA-256 `CA:8C:EC:4E:…:C2:8D`). La clé, `key.properties` et les fichiers de sauvegarde sont ignorés par git.
- **Cible** : targetSdk 36 et compileSdk 36, comme Google Play l'exige depuis le 31 août 2026.
- **Pages mémoire de 16 Ko** : toutes les bibliothèques natives sont alignées (`zipalign -c -P 16` réussi).
- **Taille** : AAB de 55,6 Mo. Sur un téléphone arm64, l'APK pèse environ 21 Mo.
- **Réduction du code** : R8 et la réduction des ressources sont activés.
- **Polices** : elles sont incluses dans l'appli et ne se téléchargent jamais (`GoogleFonts.config.allowRuntimeFetching = false`).
- **TalkBack** : tous les boutons s'activent au lecteur d'écran. Un test (`test/semantics_tap_test.dart`) empêche une régression.
- **Politique de confidentialité** : texte prêt dans `docs/confidentialite.html` (contact : contact@capslockdev.com), à mettre en ligne.

Commande de build, une fois le code commité :

```
shorebird release android
```

Le fichier à envoyer est `build/app/outputs/bundle/release/app-release.aab`. Ne pas utiliser `flutter build appbundle` : ce fichier-là ne pourrait pas recevoir de patch Shorebird. `shorebird release android --dry-run` vérifie tout sans rien publier.

## Reste à faire

1. **Garder la clé d'envoi en lieu sûr** : `upload-keystore.p12` et ses mots de passe dans un gestionnaire de mots de passe, hors de ce PC. Avec la signature d'application Play, une clé d'envoi perdue peut être réinitialisée, mais cela prend plusieurs jours.
2. **Mettre la politique de confidentialité en ligne** (contact : contact@capslockdev.com). Hébergement possible : GitHub Pages, Google Sites ou un site existant. Coller l'URL dans la Play Console.
3. **Remplir la fiche « Sécurité des données »** de la Play Console, avec les réponses ci-dessous.
4. **Classification du contenu** : questionnaire IARC. L'appli n'a ni violence, ni contenu sexuel, ni jeu d'argent. Il n'y a pas non plus d'échange entre utilisateurs dans l'appli, le partage passe par WhatsApp.
5. **Public cible** : choisir les tranches d'âge. Sans ciblage des moins de 13 ans, aucune exigence « Famille » ne s'applique.
6. **Fiche du Store** :
   - icône 512 × 512 (`assets/brand/icon.png`, à exporter en 512) ;
   - bannière 1024 × 500 ;
   - au moins 2 captures d'écran de téléphone ;
   - description courte (80 caractères au maximum) et description complète.
7. **Test fermé obligatoire** : un compte développeur personnel créé après novembre 2023 doit faire tester l'appli par au moins 12 testeurs pendant 14 jours avant la production.
8. **Tester sur d'autres téléphones**, si possible pendant le test fermé. Jusqu'ici, l'appli n'a été testée que sur un Samsung sous Android 13. Il faudrait au moins :
   - un Android 14 ou 15 ;
   - un petit écran ;
   - un téléphone sans WhatsApp Business.
9. **WhatsApp Business refuse les sons avant 2.26.49.71** ([WhatsApp/stickers#1185](https://github.com/WhatsApp/stickers/issues/1185)). Stikio 1.0.0 (2) ne redonne pas les sons à Business après une mise à jour de Business : le pack relu devient muet. Corrigé dans le code Android (`WaSoundPolicy`), donc livré par la version 2.0.0 (3). Pas par un patch Shorebird : il ne change que le Dart, et la relecture unique des packs serait consommée sans le correctif.
10. **Commiter le travail en cours** avant de construire la version envoyée.

## Fiche « Sécurité des données » : réponses

Les créations ne quittent jamais le téléphone. Deux bibliothèques envoient des données techniques :

- **Google ML Kit** (détourage) : des statistiques techniques envoyées à Google. Source : <https://developers.google.com/ml-kit/android-data-disclosure>
- **Shorebird** (mises à jour) : à chaque recherche de patch, la version de l'appli, le numéro de patch, la plateforme, l'architecture et un **identifiant aléatoire d'installation**, créé sur le téléphone (`clientId` dans le protocole Shorebird).

| Question | Réponse |
|---|---|
| L'appli collecte-t-elle ou partage-t-elle des types de données requis ? | **Oui** (ML Kit et Shorebird) |
| Les données sont-elles chiffrées en transit ? | **Oui** (HTTPS) |
| Les utilisateurs peuvent-ils demander la suppression des données ? | Pas de demande possible : les statistiques ML Kit sont gérées par Google, et l'identifiant Shorebird n'est rattaché à personne. Les créations ne quittent pas le téléphone. |

Types de données à cocher :

| Catégorie | Type | Collecté | Partagé | Facultatif | Finalité |
|---|---|---|---|---|---|
| Infos et performances de l'appli | Diagnostics | Oui | Non | Non | Analyses (statistiques d'usage, diagnostic) |
| Infos et performances de l'appli | Autres infos sur les performances de l'appli | Oui | Non | Non | Analyses |
| Identifiants de l'appareil ou autres | Identifiant aléatoire d'installation (Shorebird) | Oui | Non | Non | Fonctionnement de l'appli (mises à jour), Analyses (nombre d'installations à jour) |

Pourquoi « Partagé : Non » : Google (ML Kit) et Shorebird traitent ces données comme prestataires (« fournisseurs de services »), ce qui n'est pas un partage au sens de Play.

Ce qu'il ne faut **pas** cocher, et pourquoi :

| Type | Raison |
|---|---|
| Photos, vidéos | Elles restent sur le téléphone. Le détourage se fait sur l'appareil. |
| Enregistrements audio | Les sons enregistrés au micro restent sur le téléphone. Play ne compte comme collecte que ce qui quitte l'appareil. |
| Identifiant matériel (IMEI, identifiant publicitaire...) | Personne n'en collecte : l'identifiant Shorebird est aléatoire, créé à l'installation. ML Kit utilise Firebase Installations pour sa configuration à distance : relire la section « Firebase installations » de la page Google avant d'envoyer la fiche. |

## Permissions déclarées

| Permission | Origine | Utilité |
|---|---|---|
| `RECORD_AUDIO` | Stikio | Enregistrer le son d'un sticker, seulement à l'appui sur le bouton |
| `WRITE_EXTERNAL_STORAGE` (Android 9 et moins) | Stikio | Enregistrer la vidéo d'un sticker sonore dans la galerie |
| `INTERNET` | Stikio (Shorebird), ML Kit | Téléchargement des patches Shorebird, statistiques ML Kit |
| `ACCESS_NETWORK_STATE` | Lecteur vidéo (media3) | Aucune utilisation réseau par Stikio pour la vidéo |
| `WAKE_LOCK` | Lecteur vidéo (media3) | Lecture des aperçus vidéo |

Aucune permission photo, vidéo, contacts ou localisation : la galerie passe par le sélecteur d'Android, sans permission.

Les stickers déjà dans WhatsApp (« Synchroniser ») passent aussi par le sélecteur d'Android : l'utilisateur ouvre le dossier `WhatsApp Stickers`, Stikio garde un accès en lecture seule. Onglets : Récents (par date), Packs et Créés (étiquettes que WhatsApp écrit dans ses fichiers), par pages de 60. Les favoris sont illisibles hors de WhatsApp. Les sons aussi : le fichier d'un sticker n'en contient que l'empreinte (`sound-sha256`), le son est dans l'espace privé de WhatsApp. Les stickers propres à WhatsApp sont masqués. Rien à déclarer dans la Play Console. La politique de confidentialité en parle : la republier (`firebase deploy`) avant la version qui contient cette fonction. Le code Android a changé, il faut donc une nouvelle version sur le Play Store, un patch Shorebird ne suffit pas.
