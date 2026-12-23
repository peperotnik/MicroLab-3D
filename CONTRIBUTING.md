# Contributing to MicroLab 3D

Bug reports, ideas, new parts and code are welcome.

## Before you start

- **Bugs:** open an issue with the steps, what you expected, and what happened. Attach the `.microlab.json` project if there is one (`%APPDATA%\Godot\app_userdata\MicroLab 3D\projects\`).
- **Larger changes:** open an issue first, so that we can agree on the approach before you spend time on it.

## Setup

1. Install [Godot 4.8 stable](https://godotengine.org/download) (standard build, not .NET).
2. Fork and clone the repository, then create a branch from `main`.
3. Import once. This also builds the class cache that the tests need:

   ```powershell
   & "<path to Godot console exe>" --headless --path . --import
   ```

## Rules for code

Read [docs/architecture.md](docs/architecture.md) first. The most important points:

- **Millimeters everywhere.** Data, JSON and UI measurements are in mm, and 1 Godot unit is 10 mm. Convert only through `scripts/core/units.gd`; never write `* 0.1` inline.
- **Minimal scenes.** `.tscn` files hold a root node and a script. Geometry, materials and UI are built in GDScript.
- **Static typing** in all GDScript.
- **No fake features.** Every button does something, or it is disabled and labelled "Coming Soon".
- **Collision Layers 1–4** have fixed meanings.
- Project files stay readable by older saves: new fields are optional and `schema_version` stays `1`.

## Tests

Every change has to pass the zero-error check and every suite. New behavior needs new checks.

```powershell
$godot = "<path to Godot console exe>"
& $godot --headless --path . --quit
Get-ChildItem tests\test_*.gd | ForEach-Object { & $godot --headless --path . --verbose --script "res://tests/$($_.Name)" }
```

There must be no errors, warnings or leaks in the output.

## Pull requests

- Keep one topic per pull request and describe what changed and how you tested it.
- Add a screenshot for visible changes.
- Add a line to [CHANGELOG.md](CHANGELOG.md).
- For models, fonts, sounds and images, name the author, source and license in [CREDITS.md](CREDITS.md). Assets must allow commercial redistribution (for example CC0, CC BY or OFL). Assets under NC or ND licenses cannot be accepted.

## Contributor license

MicroLab 3D is available to everyone under the [PolyForm Noncommercial License 1.0.0](LICENSE). The project maintainer may also distribute it commercially, for example on Steam. For this to be possible, the following applies to every contribution.

By submitting a pull request, you agree that:

1. **You keep the copyright** to your contribution.
2. **License to the maintainer.** For every contribution that is accepted, you grant the project maintainer Olexander Chernychenko (peperotnik) a perpetual, worldwide, non-exclusive, royalty-free, irrevocable, transferable and sublicensable license to use, copy, modify, publish, distribute, sell and relicense it, as part of MicroLab 3D or of works based on it. This includes **commercial distribution**, for example paid releases on Steam and other stores, and distribution under other license terms.
3. **Patents.** You grant the maintainer, and everyone who receives MicroLab 3D from the maintainer, a license to those of your patents that your contribution would otherwise infringe.
4. **License to everyone else.** Your contribution is also available to the public under the license of this repository.
5. **It is yours to give.** You wrote the contribution or have the right to submit it under these terms, and you have named the source and license of all third-party material in it. If your employer has rights to your work, you have their permission.
6. **No payment and no warranty.** You are not owed any payment for the contribution, and you provide it as is.

If you cannot agree to this, please open an issue that describes your idea instead of a pull request.
