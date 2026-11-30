"""jdm daemon: owns every download and keeps running without the window (ADR-0001).

Phase 0 serves only `health`. Download endpoints arrive in Phase 3 as `def:protect`
(ADR-0007's local account); `health` stays public so clients can probe the daemon.
"""

import from core.version { VERSION }

def:pub health -> dict[str, str] {
    return {"status": "ok", "version": VERSION};
}
