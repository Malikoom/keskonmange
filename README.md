# KesKonMange

Le frigo, les repas et les courses de la famille. Un seul `index.html`, sans framework, hébergé sur GitHub Pages, installable et utilisable hors ligne.

## Données
- Projet Supabase dédié, schéma `kkm`. Pour l'installer : coller `sql/01_schema.sql` dans l'éditeur SQL et l'exécuter une fois. Le résultat donne le lien personnel de la première personne.
- L'appli n'appelle que les fonctions `public.kkm_*`. Chacune vérifie la clé personnelle ; la base n'en garde que l'empreinte.
- Un membre simple lit tout et n'écrit que dans les courses. Un admin gère tout. C'est vérifié côté serveur.
- Chaque modification part objet par objet ; en cas de conflit sur le même objet, la dernière écriture gagne.

**Ne jamais mettre de lien personnel dans ce dépôt.**
- `p` = pour combien de personnes (produits, repas, articles). « 3 parts de … » et « … pour 4 » sont compris à la saisie. Un ingrédient manque si le stock, moins les repas prévus avant, ne couvre pas le repas.
