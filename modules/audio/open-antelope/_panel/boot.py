"""Run Antelope's galaxy32 control panel (a frozen PyInstaller app built for
macOS) on Linux, from the user's own copy.

No Antelope code is in here. The launcher (antelope-panel) unpacks the
user's galaxy32.app with pyinstxtractor into a cache, and lays out an overlay
directory holding only the vendor packages (antelope, app, settingspy,
zeroconf, ifaddr, appnope) and the app's `resources` package, as symlinks.
This module puts that overlay *after* the interpreter's stdlib and
site-packages (so PyQt5, numpy, psutil, netifaces and the stdlib are the
Linux ones from the Nix env, never the frozen macOS copies), patches the few
macOS/installation assumptions, and runs the panel's own main.pyc.

Environment (set by the launcher):
  OA_PANEL_MAIN     the extracted main.pyc
  OA_PANEL_OVERLAY  the overlay directory
  OA_DATA_DIR       where the panel keeps its state (.AntelopeAudio/...)
"""

import marshal
import os
import sys


def _patch_paths(data_dir):
    """The panel keeps preferences, sessions, logs and the Manager Server
    install under ~/.AntelopeAudio on Linux (/Users/Shared/.AntelopeAudio on
    macOS). Point that at OA_DATA_DIR. The paths are computed when
    bundle_config and log are imported, so expanduser('~') is redirected
    only for those two imports."""
    real = os.path.expanduser

    def redirected(p):
        return data_dir if p == "~" else real(p)

    os.path.expanduser = redirected
    try:
        from antelope.sw_bundle import bundle_config  # noqa: F401
        from antelope import log  # noqa: F401
    finally:
        os.path.expanduser = real
    # Session files: the user's real home, as on macOS.
    bundle_config.sessions_file_default_dir = real("~")


class _AfterImport:
    """sys.meta_path hook: run `patch(module)` right after the vendor code
    imports `name` (patching earlier would import it out of order)."""

    def __init__(self, name, patch):
        self.name, self.patch = name, patch

    def find_spec(self, fullname, path=None, target=None):
        if fullname != self.name:
            return None
        import importlib.util

        sys.meta_path.remove(self)
        try:
            spec = importlib.util.find_spec(fullname)
        finally:
            sys.meta_path.insert(0, self)
        if spec is None or spec.loader is None:
            return spec
        loader, patch = spec.loader, self.patch

        class _Loader:
            def create_module(self, spec):
                return loader.create_module(spec)

            def exec_module(self, module):
                loader.exec_module(module)
                patch(module)

        spec.loader = _Loader()
        return spec


def _patch_guitar_cab(guitar_cab):
    """GuitarCab loads Antelope's CabLib (Windows DLL / macOS dylib) to
    render cabinet IRs; there is no Linux build. Without it the cab still
    shows, it just cannot compute IRs locally."""
    orig = guitar_cab.GuitarCab._load_dll

    def _load_dll(self):
        try:
            return orig(self)
        except (TypeError, OSError) as e:
            if not getattr(guitar_cab.GuitarCab, "_oa_warned", False):
                guitar_cab.GuitarCab._oa_warned = True
                print("open-antelope: no CabLib on Linux (%r)" % (e,), file=sys.stderr)
            return None

    guitar_cab.GuitarCab._load_dll = _load_dll


def main():
    overlay = os.environ["OA_PANEL_OVERLAY"]
    main_pyc = os.environ["OA_PANEL_MAIN"]
    data_dir = os.environ["OA_DATA_DIR"]
    os.makedirs(data_dir, exist_ok=True)

    # After stdlib + site-packages: the overlay only adds what they lack.
    sys.path.append(overlay)
    # main.pyc sets these first thing; the patches below import settings.
    from pkg_resources import resource_filename

    os.environ["SETTINGSPY_MODULE"] = "app.settings"
    os.environ["SETTINGSPY_CATALOG"] = resource_filename("resources", "variables")

    _patch_paths(data_dir)

    sys.meta_path.insert(0, _AfterImport("antelope.ui.afx.guitar_cab", _patch_guitar_cab))

    with open(main_pyc, "rb") as f:
        f.read(16)  # 3.8 pyc header
        code = marshal.load(f)

    sys.argv[0] = "galaxy32"
    g = {"__name__": "__main__", "__file__": main_pyc, "__builtins__": __builtins__}
    exec(code, g)


if __name__ == "__main__":
    main()
