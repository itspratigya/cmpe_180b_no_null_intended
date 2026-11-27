"""TEST STAND-IN for streamlit. Records what the app draws and answers widgets from SCRIPT.

SCRIPT maps a widget key to the value it should return (otherwise the default is used:
first option / given value / False for buttons). A button stays pressed only for one run
(call press(key) before run_page to press it).
"""
import datetime


class Rerun(Exception):
    pass


class _State(dict):
    def __getattr__(self, k):
        return self[k]


session_state = _State()
SCRIPT = {}
PRESSED = set()
LOG = []          # (kind, text)
_form_submit = set()


def reset():
    session_state.clear(); SCRIPT.clear(); PRESSED.clear(); LOG.clear()


def press(*keys):
    PRESSED.update(keys)


def messages(kind=None):
    return [t for k, t in LOG if kind is None or k == kind]


def _log(kind, text=""):
    LOG.append((kind, str(text)))


class _Ctx:
    def __enter__(self):
        return self

    def __exit__(self, *a):
        return False

    def __getattr__(self, name):
        return globals()[name]


def _widget(label, key, default):
    key = key or label
    value = SCRIPT.get(key, default)
    if key not in session_state or key in SCRIPT:
        session_state[key] = value
    _log("widget", f"{label}={value!r}")
    return session_state[key]


def set_page_config(**k): _log("page_config")
def title(t): _log("title", t)
def subheader(t): _log("subheader", t)
def write(t): _log("write", t)
def caption(t): _log("caption", t)
def divider(): pass
def info(t): _log("info", t)
def warning(t): _log("warning", t)
def error(t): _log("error", t)
def success(t): _log("success", t)
def metric(label, value, *a, **k): _log("metric", f"{label}={value}")
def dataframe(df, **k): _log("dataframe", len(df)); DATAFRAMES.append(df)
def bar_chart(d, **k): _log("bar_chart", len(d))
def line_chart(d, **k): _log("line_chart", len(d))
def download_button(label, data, *a, **k): _log("download", len(data)); return False
def rerun(): raise Rerun()


DATAFRAMES = []


def text_input(label, key=None, value="", type="default", **k): return _widget(label, key, value)
def number_input(label, key=None, value=0, **k): return _widget(label, key, value)
def checkbox(label, key=None, **k): return _widget(label, key, False)
def date_input(label, value=None, key=None, **k): return _widget(label, key, value or datetime.date.today())
def slider(label, min_value, max_value, value, key=None, **k): return _widget(label, key, value)


def selectbox(label, options, key=None, index=0, format_func=str, **k):
    options = list(options)
    for o in options:
        format_func(o)           # make sure every label can be built
    default = options[index] if options else None
    value = SCRIPT.get(key or label, default)
    session_state[key or label] = value
    _log("widget", f"{label}={value!r}")
    return value


def multiselect(label, options, key=None, format_func=str, **k):
    for o in options:
        format_func(o)
    return _widget(label, key, [])


def radio(label, options, key=None, **k):
    k.pop("horizontal", None)
    options = list(options)
    k_ = key or label
    value = SCRIPT.get(k_, session_state.get(k_, options[0]))
    session_state[k_] = value
    return value


def button(label, key=None, on_click=None, args=(), kwargs=None, disabled=False, **k):
    key = key or label
    if key in PRESSED and not disabled:
        PRESSED.discard(key)
        if on_click:
            on_click(*args, **(kwargs or {}))
        _log("button", key)
        return True
    return False


def form_submit_button(label, **k):
    key = "submit:" + label
    if key in PRESSED:
        PRESSED.discard(key)
        return True
    return False


def columns(spec, **k):
    n = spec if isinstance(spec, int) else len(spec)
    return [_Ctx() for _ in range(n)]


def tabs(labels): return [_Ctx() for _ in labels]
def form(key, **k): return _Ctx()
def expander(label, **k): return _Ctx()
sidebar = _Ctx()


def time_input(label, value=None, key=None, **k):
    return _widget(label, key, value or datetime.time(12, 0))
