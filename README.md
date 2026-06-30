# Notch for Claude

> Un **Dynamic Island** nativo de macOS para [Claude Code](https://claude.com/claude-code).

Un panel flotante que vive bajo el notch y muestra, en tiempo real, el estado de tu
sesión de Claude Code activa: modelo, tiempo de ejecución, uso de contexto, tokens
restantes y la lista de tareas to-do. Se expande y colapsa estilo Dynamic Island, parece
nativo y **nunca le roba el foco a tu terminal**.

Es un render puro de los archivos que Claude Code ya escribe en `~/.claude` — **sin hooks,
sin tocar tu configuración, sólo lectura**.

## Captura

<p align="center">
  <img src="assets/image.png" alt="Notch for Claude en acción" width="640">

  
  <img src="assets/image2.png" alt="Notch for Claude en acción" width="640">
</p>

## Características

- **Pill colapsado → panel expandido**, con la animación de Dynamic Island.
- **Estado de sesión en vivo**: modelo, runtime, contexto usado y tokens restantes.
- **Tareas to-do**: estado (en espera / en curso / listo), tarea actual y progreso.
- **No roba el foco**: panel `.nonactivatingPanel`; seguís escribiendo en la terminal.
- **Cero config**: no escribe hooks ni toca `~/.claude/settings.json`. Sólo lee.
- **Sin dependencias externas**: SwiftUI + AppKit puro.

## Requisitos

- macOS 14 o superior.
- Xcode 16+ (probado con Xcode 26 / Swift 6).
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) si querés regenerar el proyecto
  (`brew install xcodegen`).

## Instalación

```bash
git clone https://github.com/martin-ferreira-o/notch-for-claude.git
cd notch-for-claude

# (opcional) regenerar el .xcodeproj desde project.yml
xcodegen generate

# build
xcodebuild -project NotchForClaude.xcodeproj -scheme NotchForClaude -configuration Debug build
```

O simplemente abrí `NotchForClaude.xcodeproj` en Xcode y dale a **Run**.

## Uso

Corré la app (Run en Xcode, o abrí el `.app` generado). El panel aparece bajo el notch
y se actualiza solo mientras Claude Code trabaja:

- Detecta automáticamente la sesión activa leyendo el transcript más reciente en
  `~/.claude/projects/` y las tareas en `~/.claude/tasks/`.
- Hacé click en el pill para expandir/colapsar el panel.
- No necesita ninguna configuración: si Claude Code está corriendo, el notch lo refleja.

> Para apuntar a otro home de Claude (tests, sandbox), seteá `NOTCH_CLAUDE_HOME`.

## Tests

```bash
xcodebuild -project NotchForClaude.xcodeproj -scheme NotchForClaude test
```

## Cómo funciona

La app no se integra con Claude Code vía API ni hooks: **observa archivos**.

| Archivo | De dónde sale |
|---|---|
| `~/.claude/projects/<cwd>/<uuid>.jsonl` | Transcript → modelo + uso de contexto |
| `~/.claude/tasks/<uuid>/N.json` | Lista de tareas to-do |

Un poll de 1 s con chequeo de `mtime` detecta cambios y repuebla el estado. Todo el
parsing vive aislado en `ClaudeWatcher.swift` (el formato del transcript es interno y no
documentado, así que puede cambiar entre versiones de Claude Code).

## Licencia

MIT.
