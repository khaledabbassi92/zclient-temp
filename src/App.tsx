import { useState } from 'react';
import { Check, Copy, Download, FolderOpen } from 'lucide-react';
import {
  BASE_COMMIT,
  PACKAGED_FILES,
  REFACTORED_FILES,
  UNIFIED_PATCH,
  ZIP_SIZE_KB,
} from './data/godotRefactor';

type ViewMode = 'files' | 'diff' | 'tree' | 'audit';

const AUDIT_ROWS = [
  { file: 'scripts/ui/command_chat.gd', status: 'Refactored', note: 'Horror radio comms: timestamps, COMMS header, All/Radio/Hive/Cmd filters with unread counts, RADIO › / CMD › prompt cue, repeated Tab cycling, PgUp/PgDn scroll, 30-entry history, safe BBCode escaping, crimson glitch jitter on Hive alerts and errors.' },
  { file: 'scripts/ui/main_menu.gd', status: 'Refactored', note: 'Single global ZSERVER (Online/Offline, players, measured HTTP ping, Connect/Reconnect, clear error state), auth/register flow, Audio/Display/Controls/Gameplay Settings, Controls list. Preserves servers_listed.' },
  { file: 'scripts/ui/game_hud.gd', status: 'Refactored', note: 'Minimal survival-horror HUD (wave, player count, HP numeral + hairline bar, active weapon without fake ammo, hairline crosshair hit ticks, atmospheric Hive Mind flicker, downed state). Tick/RTT diagnostics moved to Pause → Settings → Gameplay. 4-item Pause menu.' },
  { file: 'shaders/damage_vignette.gdshader', status: 'Updated', note: 'Preserves intensity uniform; adds subtle contextual interference jitter.' },
  { file: 'shaders/horror_crt.gdshader', status: 'Updated', note: 'Preserves scanline/grain/vignette uniforms; adds subtle interference tear.' },
  { file: 'scripts/autoload/app_config.gd', status: 'Unchanged', note: 'All settings keys, buses, and input actions preserved.' },
  { file: 'scripts/autoload/game_event_bus.gd', status: 'Unchanged', note: 'All signals preserved intact.' },
  { file: 'scripts/autoload/zserver_client.gd', status: 'Unchanged', note: 'Protocol v1 networking, auth/register, reconnect, and discovery untouched.' },
  { file: 'scripts/autoload/world_sync_manager.gd', status: 'Unchanged', note: 'Entity sync and drift snap untouched.' },
  { file: 'scripts/entities/local_player.gd', status: 'Unchanged', note: 'Movement, aiming, weapons, and set_pause_blocked untouched.' },
  { file: 'Rust server (ZServer-Engine)', status: 'Unchanged', note: 'Zero server modifications required. Protocol v1 omits ammo, so HUD omits fake ammo.' },
];

export default function App() {
  const [view, setView] = useState<ViewMode>('files');
  const [selectedPath, setSelectedPath] = useState<string>(REFACTORED_FILES[0].path);
  const [copied, setCopied] = useState<boolean>(false);

  const activeFile =
    REFACTORED_FILES.find((f) => f.path === selectedPath) ?? REFACTORED_FILES[0];

  const handleCopy = async () => {
    const text = view === 'diff' ? UNIFIED_PATCH : activeFile.content;
    try {
      await navigator.clipboard.writeText(text);
      setCopied(true);
      window.setTimeout(() => setCopied(false), 1600);
    } catch {
      // Clipboard may be restricted
    }
  };

  return (
    <div className="min-h-screen w-full bg-[#08090b] text-[#dedcd4] flex flex-col overflow-x-hidden">
      {/* Subtle crimson top hairline */}
      <div className="h-[1px] w-full bg-[#b8322c]/45 shrink-0" />

      {/* Header */}
      <header className="w-full max-w-[1360px] mx-auto px-6 md:px-10 py-6 border-b border-white/10 flex flex-col md:flex-row md:items-end justify-between gap-5">
        <div className="flex flex-col gap-1.5">
          <h1
            className="text-[32px] leading-none font-semibold tracking-[0.03em] text-[#eceae2]"
            style={{ fontFamily: 'var(--font-display)' }}
          >
            ZClient-System · Godot 4
          </h1>
          <div className="text-xs text-[#8c8e94] flex flex-wrap items-center gap-2">
            <span>
              Base <span className="font-mono text-[#b5b7bd]">{BASE_COMMIT.slice(0, 7)}</span>
            </span>
            <span aria-hidden="true">·</span>
            <span className="tabular-nums">{PACKAGED_FILES.length} Godot files</span>
            <span aria-hidden="true">·</span>
            <span className="tabular-nums">{ZIP_SIZE_KB} KB zip</span>
            <span aria-hidden="true">·</span>
            <span>Static checks passed (0 errors)</span>
          </div>
        </div>

        <div className="flex flex-wrap items-center gap-2.5 shrink-0">
          <a
            href="/ZClient-System-Godot4.zip"
            download="ZClient-System-Godot4.zip"
            className="inline-flex items-center gap-2 px-4 py-2.5 text-sm font-medium bg-[#962622] hover:bg-[#b02d28] border border-[#b83631]/75 text-[#f4f2ec] transition-colors whitespace-nowrap"
          >
            <Download className="h-4 w-4" strokeWidth={1.6} />
            <span>Download Godot Project (.zip)</span>
          </a>
          <a
            href="/zclient-ui-refactor.patch"
            download="zclient-ui-refactor.patch"
            className="inline-flex items-center gap-1.5 px-4 py-2.5 text-xs border border-white/15 bg-white/[0.03] hover:bg-white/[0.08] text-[#dedcd4] transition-colors whitespace-nowrap"
          >
            <span>Download .patch</span>
          </a>
        </div>
      </header>

      {/* Quick plug-in steps */}
      <div className="w-full max-w-[1360px] mx-auto px-6 md:px-10 py-3.5 border-b border-white/[0.07] text-xs text-[#9a9ca2] flex flex-wrap items-center gap-x-6 gap-y-1.5">
        <span>1. Extract <span className="font-mono text-[#dedcd4]">ZClient-System-Godot4.zip</span></span>
        <span>2. Open <span className="font-mono text-[#dedcd4]">project.godot</span> in Godot 4</span>
        <span>3. Or apply <span className="font-mono text-[#dedcd4]">git apply zclient-ui-refactor.patch</span> in your existing repo</span>
      </div>

      {/* Navigation tabs */}
      <div className="w-full max-w-[1360px] mx-auto px-6 md:px-10 pt-4 pb-2 flex items-center justify-between gap-4 border-b border-white/10">
        <nav className="flex items-center gap-6 text-xs" aria-label="Project Inspector">
          {([
            ['files', 'Modified GDScript & Shaders'],
            ['tree', 'Included Project Files'],
            ['diff', 'Unified Git Diff'],
            ['audit', 'Compatibility Audit'],
          ] as const).map(([id, label]) => (
            <button
              key={id}
              type="button"
              onClick={() => setView(id)}
              className={`pb-2 border-b transition-colors whitespace-nowrap cursor-pointer ${
                view === id
                  ? 'border-[#dedcd4] text-[#eceae2]'
                  : 'border-transparent text-[#7c7f86] hover:text-[#dedcd4]'
              }`}
            >
              {label}
            </button>
          ))}
        </nav>

        {(view === 'files' || view === 'diff') && (
          <div className="flex items-center gap-4 text-xs pb-2 shrink-0">
            {view === 'files' && (
              <a
                href={`/godot/${activeFile.path}`}
                download={activeFile.path.split('/').pop()}
                className="text-[#8c8e94] hover:text-[#dedcd4] transition-colors whitespace-nowrap"
              >
                Download file
              </a>
            )}
            <button
              type="button"
              onClick={handleCopy}
              className="inline-flex items-center gap-1.5 text-[#8c8e94] hover:text-[#dedcd4] transition-colors cursor-pointer whitespace-nowrap"
            >
              {copied ? (
                <Check className="h-3.5 w-3.5 text-[#6fa682]" />
              ) : (
                <Copy className="h-3.5 w-3.5" />
              )}
              <span>{copied ? 'Copied' : 'Copy'}</span>
            </button>
          </div>
        )}
      </div>

      {/* Main content */}
      <main className="flex-1 w-full max-w-[1360px] mx-auto px-6 md:px-10 py-6 flex flex-col min-h-0">
        {view === 'files' && (
          <div className="flex flex-1 flex-col lg:flex-row gap-6 min-h-[560px]">
            <aside className="w-full lg:w-[290px] shrink-0 flex flex-col gap-1">
              {REFACTORED_FILES.map((file) => {
                const active = file.path === activeFile.path;
                return (
                  <button
                    key={file.path}
                    type="button"
                    onClick={() => setSelectedPath(file.path)}
                    className={`text-left px-3.5 py-3 border transition-colors cursor-pointer ${
                      active
                        ? 'bg-white/[0.06] border-white/15 text-[#eceae2]'
                        : 'bg-transparent border-transparent hover:bg-white/[0.03] text-[#8c8e94]'
                    }`}
                  >
                    <div className="font-mono text-[11.5px] truncate">{file.path}</div>
                    <div className="mt-1 text-[11px] text-[#6d7076] tabular-nums">
                      {file.role} · {file.lines} lines
                    </div>
                  </button>
                );
              })}
            </aside>

            <section className="flex-1 min-w-0 flex flex-col border border-white/10 bg-[#0b0d10]">
              <div className="px-5 py-3.5 border-b border-white/[0.08] flex flex-col sm:flex-row sm:items-center justify-between gap-2">
                <span className="font-mono text-xs text-[#eceae2]">{activeFile.path}</span>
                <span className="text-[11px] text-[#7c7f86] tabular-nums">{activeFile.lines} lines</span>
              </div>
              <div className="px-5 py-3 border-b border-white/[0.06] text-xs text-[#9c9ea4] leading-relaxed">
                {activeFile.summary}
              </div>
              <pre className="flex-1 overflow-auto p-5 text-[11.5px] leading-relaxed font-mono text-[#d8d5cc] max-h-[68vh]">
                {activeFile.content}
              </pre>
            </section>
          </div>
        )}

        {view === 'tree' && (
          <div className="border border-white/10 bg-[#0b0d10] p-6">
            <div className="flex items-center gap-2 text-xs text-[#a5a7ad] mb-4 pb-3 border-b border-white/[0.08]">
              <FolderOpen className="h-4 w-4 text-[#8c8e94]" strokeWidth={1.5} />
              <span className="font-mono">ZClient-System-Godot4.zip</span>
              <span aria-hidden="true">·</span>
              <span className="tabular-nums">{PACKAGED_FILES.length} files (scenes, scripts, shaders, config — no Python SDK or editor cache)</span>
            </div>
            <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-x-8 gap-y-1.5 font-mono text-[11.5px]">
              {PACKAGED_FILES.map((p) => {
                const modified = REFACTORED_FILES.some((f) => f.path === p);
                return (
                  <div
                    key={p}
                    className={`py-1 flex items-center justify-between gap-2 border-b border-white/[0.04] ${
                      modified ? 'text-[#eceae2]' : 'text-[#7e8087]'
                    }`}
                  >
                    <span className="truncate">{p}</span>
                    {modified && <span className="text-[10px] text-[#d15c58] shrink-0">updated</span>}
                  </div>
                );
              })}
            </div>
          </div>
        )}

        {view === 'diff' && (
          <section className="border border-white/10 bg-[#0b0d10] flex flex-col">
            <div className="px-5 py-3 border-b border-white/[0.08] text-xs text-[#8c8e94]">
              Apply locally inside your repo root: <span className="font-mono text-[#dedcd4]">git apply zclient-ui-refactor.patch</span>
            </div>
            <pre className="overflow-auto p-5 text-[11px] leading-relaxed font-mono max-h-[70vh]">
              {UNIFIED_PATCH.split('\n').map((line, i) => {
                let cls = 'text-[#8c8e94]';
                if (line.startsWith('+++') || line.startsWith('---') || line.startsWith('diff --git')) {
                  cls = 'text-[#eceae2] font-medium';
                } else if (line.startsWith('@@')) {
                  cls = 'text-[#b5a07a]';
                } else if (line.startsWith('+')) {
                  cls = 'text-[#7ea88c]';
                } else if (line.startsWith('-')) {
                  cls = 'text-[#d15c58]';
                }
                return (
                  <div key={i} className={cls}>
                    {line || ' '}
                  </div>
                );
              })}
            </pre>
          </section>
        )}

        {view === 'audit' && (
          <section className="border border-white/10 bg-[#0b0d10] px-6 py-5">
            <p className="text-xs text-[#8c8e94] leading-relaxed mb-5 max-w-[74ch]">
              Only UI scripts and subtle survival-horror shaders were changed. All autoloads, networking protocol v1,
              authentication, entity scripts, and the Rust server remain untouched. Godot is not installed in this
              container, so every script passed static checks for brackets, tab indentation, autoload/catalog symbols,
              signal handler declarations, and existing <span className="font-mono">res://</span> paths.
            </p>
            <div className="border-t border-white/10">
              {AUDIT_ROWS.map((row) => (
                <div
                  key={row.file}
                  className="grid grid-cols-1 md:grid-cols-[270px_100px_1fr] gap-2 md:gap-4 py-3 border-b border-white/[0.06] text-xs items-baseline"
                >
                  <span className="font-mono text-[#dedcd4] truncate">{row.file}</span>
                  <span
                    className={
                      row.status === 'Refactored'
                        ? 'text-[#d15c58]'
                        : row.status === 'Updated'
                          ? 'text-[#b5a07a]'
                          : 'text-[#6fa682]'
                    }
                  >
                    {row.status}
                  </span>
                  <span className="text-[#8c8e94] leading-relaxed">{row.note}</span>
                </div>
              ))}
            </div>
          </section>
        )}
      </main>
    </div>
  );
}
