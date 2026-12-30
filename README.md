# KesKonMange

Le frigo, les repas et les courses de la famille. Un seul `index.html`, sans framework, hébergé sur GitHub Pages, installable et utilisable hors ligne.

## Données
- Schéma `kkm` de la base Supabase « VLB34 - Preprod » (choix du 30/12/2026), créé par `sql/01_schema.sql`. **Ne pas réinitialiser cette base sans sauvegarder ce schéma.**
- L'appli n'appelle que les fonctions `public.kkm_*`. Chacune vérifie la clé personnelle ; la base n'en garde que l'empreinte.
- Un membre simple lit tout et n'écrit que dans les courses. Un admin gère tout. C'est vérifié côté serveur.
- Chaque modification part objet par objet ; en cas de conflit sur le même objet, la dernière écriture gagne.

Ne jamais mettre de lien personnel dans ce dépôt.
