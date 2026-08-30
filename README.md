# Dalamud Plugins — Destrygonn

Catalogue personnel de plugins Dalamud. Une seule URL à coller dans Dalamud pour
avoir tous les plugins listés ici.

## Installation dans le jeu

En jeu : `/xlsettings` → onglet **Experimental** → **Custom Plugin Repositories** →
coller l'URL ci-dessous → **Save**.

```
https://raw.githubusercontent.com/Destrygonn/DalamudPlugins/main/repo.json
```

> `raw.githubusercontent.com` a un cache CDN d'environ 5 minutes. Si Dalamud ne voit pas
> une nouvelle version juste après un push, c'est presque toujours ça. La variante
> `https://raw.githubusercontent.com/Destrygonn/DalamudPlugins/refs/heads/main/repo.json`
> contourne souvent le problème.

## Plugins

| Plugin | Source |
|---|---|
| BeastieBuddy | [Destrygonn/BeastieBuddy](https://github.com/Destrygonn/BeastieBuddy) — fork de [rail2025/BeastieBuddy](https://github.com/rail2025/BeastieBuddy) |

## Publier une nouvelle version

`repo.json` n'est jamais édité à la main : la version y est recopiée depuis le manifeste
que le SDK Dalamud écrit au build. C'est ce qui garantit que `AssemblyVersion` colle
exactement à la DLL téléchargée par Dalamud — la cause n°1 de repo cassé.

1. Bumper `<Version>` dans le `.csproj` du plugin et ajouter une ligne au `Changelog`
   de son manifeste.

2. Builder en Release — le SDK produit `bin/Release/<Nom>/latest.zip`, déjà au bon format :

   ```
   dotnet build -c Release
   ```

3. Créer la release GitHub sur le repo du plugin, tag `v<version>`, avec `latest.zip`
   en pièce jointe. Avec le CLI GitHub :

   ```
   gh release create v7.56.0.0 bin/Release/BeastieBuddy/latest.zip --generate-notes
   ```

4. Rafraîchir le catalogue, en vérifiant au passage que l'asset répond bien :

   ```
   ./tools/Update-Plugin.ps1 -ProjectDir ../BeastieBuddy -Owner Destrygonn -Verify
   ```

5. Commit + push de ce repo. Dalamud verra la mise à jour au prochain rafraîchissement.

### Ajouter un nouveau plugin

Même commande, en pointant `-ProjectDir` ailleurs. Le script détecte le nom interne
depuis le manifeste buildé, puis ajoute l'entrée ou met à jour celle qui existe déjà.

```
./tools/Update-Plugin.ps1 -ProjectDir ../MonAutrePlugin -Owner Destrygonn -Verify
```

### Version de test

Pour publier une beta sans toucher au canal stable :

```
./tools/Update-Plugin.ps1 -ProjectDir ../BeastieBuddy -Owner Destrygonn -Tag v7.56.0.0-beta1 -Testing
```

Seuls `TestingAssemblyVersion` et `DownloadLinkTesting` bougent. Côté Dalamud, il faut
activer *Get plugin testing builds* dans les settings pour la voir.

## Pièges connus

- **`InternalName` doit être unique.** Dalamud identifie un plugin par ce champ. Tant que
  BeastieBuddy garde `InternalName: BeastieBuddy`, ce catalogue **remplace** la version de
  `rail2025` — il ne faut pas garder les deux repos actifs en même temps. Pour faire
  cohabiter les deux, renommer `<AssemblyName>` dans le csproj, `InternalName` dans le
  manifeste, et le fichier manifeste lui-même.
- **Pas de BOM dans `repo.json`.** Un BOM UTF-8 fait échouer le parsing côté Dalamud.
  Le script écrit sans BOM ; ne pas réenregistrer le fichier avec un éditeur qui en ajoute.
- **`DalamudApiLevel` doit correspondre au Dalamud installé.** Il est repris du build,
  donc il suit automatiquement la version du `Dalamud.NET.Sdk` du csproj.
