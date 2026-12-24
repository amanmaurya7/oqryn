<div align="center">
  <img src="Resources/Oqryn.png" width="120" alt="Oqryn app icon">
  <h1>Oqryn</h1>
  <p>A local-first AI assistant for macOS, built with SwiftUI and Ollama.</p>
  <p>Made by Aman</p>
</div>

## Overview

Oqryn is a native Mac workspace for chatting with local language models, organizing conversations, searching documents, and managing AI resources. It uses a dedicated Ollama process and loads a selected local model on demand.

## Features

- Streaming conversations with Markdown, code blocks, copying, editing, regeneration, search, and export.
- Multiple local Ollama models, custom model tags, and on-demand downloads.
- One loaded local model at a time. Switching, deselecting, or releasing RAM stops the managed engine.
- Projects with scoped conversations, documents, and custom instructions.
- Local document retrieval with PDF text extraction, OCR for scanned pages, DOCX, Markdown, and plain text support.
- Editable approved memories, conversation search, and temporary chats.
- Optional OpenAI-compatible, Anthropic, and Gemini API providers with explicit cloud request confirmation and Keychain-backed credentials.
- Native light, dark, and system appearance modes.

## Getting started

### Requirements

- macOS 14 or later.
- Swift 5.9 or later and Xcode Command Line Tools.
- Ollama installed locally for local inference. Apple silicon is recommended for performance.
- Sufficient free disk space for the models you choose.

Install the command line tools and Ollama if needed.

```sh
xcode-select --install
brew install ollama
```

### Build and run

Clone this repository and open its folder in a terminal.

```sh
./Scripts/build.sh
open dist/Oqryn.app
```

The build script creates an ad-hoc signed macOS application in `dist/`. Oqryn manages its own Ollama instance on loopback port `11435`. In Settings, change the executable location if Ollama is installed somewhere other than `/opt/homebrew/bin/ollama`.

### Download a local model

Open **Settings → Local model library**, choose a model, click **Download**, then select it in the chat composer.

| Model | Suggested use |
| --- | --- |
| Qwen 3.5 2B | Quick responses and lower memory use |
| Qwen 3.5 4B | Balanced everyday chat, documents, and coding |
| Qwen 3.5 9B | More complex reasoning |
| Qwen 2.5 Coder 7B | Programming and debugging |

Model weights are downloaded separately into the project’s local `Models/` directory by default. You can choose another location in Settings. Ollama models, generated build files, and private local data are excluded from Git.

## Keyboard shortcuts

| Shortcut | Action |
| --- | --- |
| Enter | Send message |
| Shift + Enter | Insert newline |
| ⌘ N | New conversation |
| ⌘ Shift N | Temporary chat |
| ⌘ F | Search chats |
| ⌘ Shift R | Release RAM |
| ⌘ Shift E | Export chat |
| ⌘ , | Settings |

## Project structure

```text
Oqryn/
├── Sources/
│   ├── AURA/           # Native app, storage, retrieval, and inference
│   ├── AURAEngine/     # Managed Ollama process supervisor
│   └── CSQLite/        # SQLite system module
├── Resources/          # App icon and branding
├── Scripts/           # Build, icon generation, and test scripts
├── Tests/             # Storage, model, prompt, and engine checks
├── Models/            # Local model downloads (gitignored)
└── dist/              # Built application (gitignored)
```

## Tests

```sh
./Scripts/test.sh
```

The checks cover storage and search, project isolation, indexing, memory deletion, the model catalog, and prompt keyboard handling.

To run a live Ollama lifecycle test, download the Qwen 3.5 4B model first, build Oqryn, then quit the app and run:

```sh
./Scripts/test-engine.sh
```

## Privacy and storage

Local inference, indexed documents, chat history, and approved memories are managed on your Mac. Cloud API calls are made only when you explicitly select and confirm a cloud provider. API keys are stored in macOS Keychain. The app provides controls to inspect, export, and delete its local data and release model memory.

## Development

The initial Git history is a feature-ordered reconstruction of the previously working local project.

Built by **Aman**.
