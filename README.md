![ToME Coach](assets/banner.svg)

![Lua](https://img.shields.io/badge/Lua-5.1-2C2D72?style=for-the-badge&logo=lua&logoColor=white)
![LuaJIT](https://img.shields.io/badge/LuaJIT-2.1-2C2D72?style=for-the-badge)
![Python](https://img.shields.io/badge/Python-3-3776AB?style=for-the-badge&logo=python&logoColor=white)
![PowerShell](https://img.shields.io/badge/PowerShell-5391FE?style=for-the-badge&logo=powershell&logoColor=white)
![T-Engine](https://img.shields.io/badge/T--Engine-1.7.6-6B8E23?style=for-the-badge)

A tactical coaching addon in development for **Tales of Maj’Eyal (ToME) 1.7.6**.

ToME Coach is designed to make challenging encounters easier to understand while preserving player control. Its planned in-game log will automatically highlight relevant threats and tactical opportunities, supporting informed decision-making and a better understanding of game mechanics.

> **Development status:** Early prototype. The game-state collector is implemented, but the coaching rules and in-game log interface are not yet available. This is not a playable release of the addon.

<a name="table-of-contents"></a>

## ![Table of Contents](assets/headers/table-of-contents.svg)

- [Planned features](#planned-features)
- [Design principles](#design-principles)
- [Current implementation](#current-implementation)
- [Development setup](#development-setup)
  - [Prerequisites](#prerequisites)
  - [Clone the project](#clone-the-project)
  - [Recommended VS Code setup](#recommended-vs-code-setup)
  - [Development commands](#development-commands)
- [Recommended Isolated Development Workflow (Windows)](#recommended-isolated-development-workflow-windows)
  - [1. Create a dedicated game directory](#1-create-a-dedicated-game-directory)
  - [2. Launch with the isolated profile](#2-launch-with-the-isolated-profile)
  - [3. Register the separate installation](#3-register-the-separate-installation)
  - [4. Build and install the addon](#4-build-and-install-the-addon)
  - [5. Workflow Loop](#5-workflow-loop)
- [Contributions](#contributions)

<a name="planned-features"></a>

## ![Planned features](assets/headers/planned-features.svg)

- **Threat awareness:** highlight dangerous enemy talents, remaining cooldowns, and relevant status effects.
- **Defensive guidance:** warn about crowd control, low health, missing defensive options, and unexplained incoming damage.
- **Tactical opportunities:** identify useful openings based on visible enemies and their observed state.
- **Configurable alerts:** choose alert categories, severity, enemy ranks, and detail levels.
- **Continuous updates:** refresh guidance as the situation changes without requiring a button or hotkey, while suppressing repeated warnings.

<a name="design-principles"></a>

## ![Design principles](assets/headers/design-principles.svg)

ToME Coach is intended to be informational and read-only. It will use deterministic Lua rules. It will not automate player actions, alter combat, modify saves, send game data over a network, or intentionally reveal hidden enemies. Provides information only in the scope of what the player can see. Anything this tool is able to do should be replicable by a player manually. No validation bypasses or hidden creature scanning should be introduced.

<a name="current-implementation"></a>

## ![Current implementation](assets/headers/current-implementation.svg)

The Lua collector returns an in-memory snapshot of player stats and resources, visible actors, talents and cooldowns, timed effects, visible hazards, and recent game log messages. The collector has a synthetic test fixture and a packaging script. Live-game compatibility, visibility behavior, and performance still need verification.

<a name="development-setup"></a>

## ![Development setup](assets/headers/development-setup.svg)

<a name="prerequisites"></a>

### ![Prerequisites](assets/headers/prerequisites.svg)

| Tool | Purpose |
| --- | --- |
| [Git](https://git-scm.com/) | Clone the repository and manage source control. |
| [LuaJIT](https://luajit.org/) 2.1 (recommended) | Run the Lua 5.1-compatible collector tests. A standard Lua 5.1 interpreter is also supported. |
| [Python](https://www.python.org/) 3.11 or newer (3.13 tested) | Build the addon archive and run the isolated Windows installation script. |
| [PowerShell](https://learn.microsoft.com/en-us/powershell/scripting/install/installing-powershell-on-windows) (Windows only) | Required for the recommended isolated Windows development workflow, including registration and installation. Windows PowerShell 5.1 is built in; PowerShell 7 is optional. |
| [Tales of Maj'Eyal](https://te4.org/) 1.7.6 | A separate installation and user-data profile are required for live integration testing. |

No pip or LuaRocks packages are required. VS Code is recommended; any editor can be used.

Verify that the development tools are available on Windows:

```powershell
git --version
luajit -v
py -3 --version
```

On macOS or Linux, use `python3 --version` instead.

<a name="clone-the-project"></a>

### ![Clone the project](assets/headers/clone-the-project.svg)

Run these commands once to create a local copy of the repository:

```sh
git clone https://github.com/btruong178/ToME-Coach.git
cd ToME-Coach
```

<a name="recommended-vs-code-setup"></a>

### ![Recommended VS Code setup](assets/headers/recommended-vs-code-setup.svg)

Install [Visual Studio Code](https://code.visualstudio.com/) and open the cloned repository folder (run `code .` from the repository root if the VS Code CLI is installed). Install the workspace-recommended extensions when VS Code prompts, or search for them in the Extensions view:

| Extension | Purpose |
| --- | --- |
| [Lua (Lua Language Server)](https://marketplace.visualstudio.com/items?itemName=sumneko.lua) | Lua completion, diagnostics, hover documentation, and navigation. |
| [StyLua](https://marketplace.visualstudio.com/items?itemName=JohnnyMorganz.stylua) | Consistent Lua formatting using the repository's StyLua configuration. |
| [Python](https://marketplace.visualstudio.com/items?itemName=ms-python.python) (optional) | Edit and debug the Python development scripts. |
| [PowerShell](https://marketplace.visualstudio.com/items?itemName=ms-vscode.PowerShell) (optional) | PowerShell language support for the Windows development workflow. |

Once StyLua is installed, Lua files are automatically formatted when saved in this workspace. The repository includes the formatting configuration, so no additional setup or formatting commands are required.

<a name="development-commands"></a>

### ![Development commands](assets/headers/development-commands.svg)

Run the following commands from the repository root as needed during development:

<a name="cmd-run-tests"></a>

#### ![Run all Lua tests](assets/headers/commands/run-tests.svg)

The test runner discovers every `test_*.lua` file in `tests/` and its subdirectories, runs each in a separate LuaJIT process, and reports the results. Add new test files using the same naming convention.

On Windows:

```powershell
py -3 run_tests.py
```

On macOS or Linux:

```sh
python3 run_tests.py
```

| Option | Purpose |
| --- | --- |
| `--lua <executable>` | Choose the Lua interpreter by name or path. The default is `luajit`. Append `--lua lua` to use Lua 5.1 if it is installed as `lua`. |
| `-h`, `--help` | Show the test runner options and exit. |

Tests use synthetic Lua snapshots; passing them does not establish live-game compatibility. Validate rendered visibility, dynamic talent getters, save integrity, and compatibility using only isolated, disposable offline characters.

<a name="cmd-package"></a>

#### ![Build the addon archive only](assets/headers/commands/package.svg)

On Windows:

```powershell
py -3 package_addon.py
```

On macOS or Linux:

```sh
python3 package_addon.py
```

The packaging command takes no options. It creates `tome-coach.teaa` in the repository root without installing it into the game.

<a name="cmd-install"></a>

#### ![Build and install the addon](assets/headers/commands/install.svg)

On Windows, complete steps 1–3 of the [isolated development workflow](#recommended-isolated-development-workflow-windows) and close the development game. The installer builds and verifies the archive, then replaces only `game\addons\tome-coach.teaa` in the registered game directory.

```powershell
py -3 dev_install.py
```

| Option | Purpose |
| --- | --- |
| `--game-dir <path>` | Override `TOME_DEV_INSTALL` for this run. The directory must still contain the [registration marker](#3-register-the-separate-installation). |
| `-h`, `--help` | Show the installer options and exit. |

To specify the isolated game directory explicitly, replace the example path with your own.

```powershell
py -3 dev_install.py --game-dir "C:\ToME Development\Game"
```

> Unpublished addons affect online validation; use only disposable offline test characters.

<a name="recommended-isolated-development-workflow-windows"></a>

## ![Recommended Isolated Development Workflow (Windows)](assets/headers/workflow.svg)

**Requirement:** Windows PowerShell 5.1 or PowerShell 7, in addition to the development tools listed above.

My recommended workflow for easy development.

Main idea is to create a separate copy of both your game and user data so it does not interfere with your actual game and saves.

To do this we will use a dedicated copy of:
   - ToME (Game itself)
   - Profile (User Data/Settings/Etc)

<a name="1-create-a-dedicated-game-directory"></a>

#### ![1. Create a dedicated game directory](assets/headers/workflow-1.svg)

Choose a writable directory outside the normal game installation.

Recommended Directory Setup:

```text
ToME Development/
├── Game/                     # Dedicated game installation
└── Profile/                  # Test settings and saves
```

Either of these methods can provide the `Game` directory:

**Option A: Download the standalone game (recommended).**

1. Open the [official downloads page](https://te4.org/download).
2. Find Tales of Maj'Eyal 1.7.6 and select **Windows → no-music**.
3. Extract the ZIP and move or rename its inner `t-engine4-windows-1.7.6`
   directory to `ToME Development\Game`.
4. Confirm `t-engine.exe` and `game\addons` are directly inside that game directory. No Steam installation or compilation is needed.

**Option B: Copy an existing Steam installation.**

1. Close ToME. In Steam, right-click the game and choose
   **Manage → Browse local files**.
2. Confirm the installed game is version 1.7.6.
3. Copy the game installation folder from `C:\Program Files (x86)\Steam\steamapps\common\TalesMajEyal` (Path if installed using default steam path) and place in dedicated development directory outside the Steam library, and rename the copy to `Game`.
4. Disable or remove unwanted third-party addons in the copied installation for clean development.

> Create an initially empty `Profile` directory for test data.

<a name="2-launch-with-the-isolated-profile"></a>

#### ![2. Launch with the isolated profile](assets/headers/workflow-2.svg)

Create a desktop shortcut to launch the development copy of ToME using a separate profile.

1. Right-click the desktop and select **New → Shortcut**.
2. Enter the following in the location field, replacing the placeholders with your own development directories:

   ```text
   "<insert development game directory here>\t-engine.exe" --home "<insert development profile directory here>" --no-steam --flush-stdout
   ```

   Example:

   ```text
   "C:\ToME Development\Game\t-engine.exe" --home "C:\ToME Development\Profile" --no-steam --flush-stdout
   ```

3. Name the shortcut `ToME Development`.
4. Right-click the shortcut, select **Properties**, and set **Start in** to your development game directory:

   ```text
   <insert development game directory here>
   ```

   Example:

   ```text
   C:\ToME Development\Game
   ```

5. Launch the game using the shortcut.

The launch arguments serve the following purposes:

- `--home`: Redirects settings and saves to the development profile.
- `--no-steam`: Disables Steam integration.
- `--flush-stdout`: Writes diagnostic output promptly to the game log.

Once the game reaches the main menu, confirm that `Profile\T-Engine\4.0` exists. Enable **Developer Mode** and **Disable all connectivity** in the game options.

Fully exit and restart the game using the development shortcut. Remain signed out and use only disposable test characters.

> **Warning:** Developer Mode permanently invalidates any character loaded while it is enabled. Never load a normal-play character in the development profile.

See the [debugging guide](https://te4.org/wiki/Debugging) and [command-line argument reference](https://te4.org/wiki/Command_Line_Arguments).

<a name="3-register-the-separate-installation"></a>

#### ![3. Register the separate installation](assets/headers/workflow-3.svg)

Register the development game directory so the addon installation script can safely locate it. This is a one-time setup that creates:

- A `.coach-dev-install` marker file identifying the dedicated game installation.
- A `TOME_DEV_INSTALL` environment variable storing its directory path.

Close the development game, open PowerShell, and replace the placeholder with your development game directory before running the following commands:

```powershell
# Specify the dedicated development game directory.
# Example: C:\ToME Development\Game
$gameDir = "<insert development game directory here>"

# Create the marker file required by the addon installer.
Set-Content -LiteralPath (Join-Path $gameDir ".coach-dev-install") `
    -Value "ToME Coach development installation 1.7.6" -Encoding ASCII -ErrorAction Stop

# Save the directory for future terminal sessions.
[Environment]::SetEnvironmentVariable("TOME_DEV_INSTALL", $gameDir, "User")

# Make it available in the current terminal session.
$env:TOME_DEV_INSTALL = $gameDir
```

Restart any open code editors or terminals if needed to pick up the new environment variable.

> Never create the marker file in the normal game installation.

<a name="4-build-and-install-the-addon"></a>

#### ![4. Build and install the addon](assets/headers/workflow-4.svg)

ToME loads addons from `.teaa` archives in its `game\addons` directory. The `dev_install.py` script builds, verifies, and installs the ToME Coach archive into the registered development game.

With the development game closed, open PowerShell in the ToME Coach repository root and run:

```powershell
py -3 dev_install.py
```

The script uses `TOME_DEV_INSTALL` to locate the development game and replaces only `Game\game\addons\tome-coach.teaa`. It refuses unmarked installations and installations without the 1.7.6 engine archive.

Alternatively, specify the development game directory explicitly:

```powershell
py -3 dev_install.py --game-dir "<insert development game directory here>"
```

Example:

```powershell
py -3 dev_install.py --game-dir "C:\ToME Development\Game"
```

The marker from Step 3 is still required when specifying the directory explicitly.

After each source change, close the development game, run the build/install command again, and relaunch using the development shortcut to load the updated addon.

<a name="5-workflow-loop"></a>

#### ![5. Workflow Loop](assets/headers/workflow-5.svg)

Once the isolated development environment is set up, repeat this workflow whenever making changes to the addon:

1. Make and save changes to the source code.
2. Run the automated tests from the repository root:

   ```powershell
   py -3 run_tests.py
   ```

3. Fix any failing tests before continuing. Close the development game, then build and install the updated addon:

   ```powershell
   py -3 dev_install.py
   ```

4. Launch the game using the development shortcut and test the changes with a disposable character.
5. Review the results and check `Game\te4_log.txt` for errors if needed. Repeat the loop as necessary.

Steps 1–3 of the initial setup do not need to be repeated unless the development installation or profile location changes.

<a name="contributions"></a>

## ![Contributions](assets/headers/contributions.svg)

Bug reports and feature suggestions are welcome through GitHub Issues. Reports should include the game version, a description of the situation, and steps to reproduce the issue where applicable. Personal information and private save files should not be included.

ToME Coach is an independent community project, not an official Tales of Maj’Eyal addon or product of the game's developers.
