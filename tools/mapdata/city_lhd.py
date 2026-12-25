"""Canonical left-hand-drive (LHD) patch helper for tools/mapdata/ real-city bakes.

London, Hong Kong, Cape Town, Sydney, Tokyo, and any future LHD city share this single
implementation instead of duplicating `inspect.getsource()` monkey-patches in every build.py.

Usage in a city's stage_geo():
    import city_lhd
    city_lhd.enable_left_hand(
        no_tanks=True,
        sign_words=MY_SIGNS,          # optional: override city_props.SIGN_WORDS
        sign_atlas=my_atlas_fn,       # optional: override city_props.sign_atlas
        tints=MY_TINTS,               # optional: override city_mesh.TINTS
        glass=MY_GLASS,               # optional: override city_mesh.GLASS
    )

Or for standalone lane builders (e.g. Tokyo expressway merge):
    street_lanes = city_lhd.make_lhd_build_lanes()
"""
import inspect
import os
import numpy as np

_LANES_OLD = "f, r = ids[m // 2:], ids[:m // 2][::-1]"
_LANES_NEW = "f, r = ids[:m // 2], ids[m // 2:][::-1]"

_STOP_OLD = 's + r * (0 if c["one"] else hw / 2)'
_STOP_NEW = 's + r * (0 if c["one"] else -hw / 2)'

_TANK_OLD = 'pr.add("tank",'
_TANK_NEW = 'False and pr.add("tank",'

_LANES_PATCHED = False
_PROPS_ORIG = None


def make_lhd_build_lanes():
    """Return a left-hand-drive copy of city_lanes.build_lanes. Fails loudly if upstream changes."""
    import city_lanes

    src = inspect.getsource(city_lanes.build_lanes)
    if _LANES_NEW in src and _LANES_OLD not in src:
        return city_lanes.build_lanes
    assert src.count(_LANES_OLD) == 1, (
        "city_lanes.build_lanes changed: expected exactly one occurrence of %r" % (_LANES_OLD,)
    )
    ns = dict(vars(city_lanes))
    exec(src.replace(_LANES_OLD, _LANES_NEW), ns)
    return ns["build_lanes"]


def patch_lanes():
    """Idempotently switch city_lanes.build_lanes in-place to left-hand driving."""
    global _LANES_PATCHED
    import city_lanes

    if _LANES_PATCHED:
        return city_lanes.build_lanes
    city_lanes.build_lanes = make_lhd_build_lanes()
    _LANES_PATCHED = True
    return city_lanes.build_lanes


def patch_props(no_tanks=True, sign_words=None, sign_atlas=None, extra_replaces=None):
    """Idempotently switch city_props.place to left-hand stop lines (and optional city overrides).

    Returns the patched `place` function (useful when a city wraps `place` to add custom props).
    """
    global _PROPS_ORIG
    import city_props

    if _PROPS_ORIG is None:
        _PROPS_ORIG = city_props.place

    src = inspect.getsource(_PROPS_ORIG)
    assert src.count(_STOP_OLD) == 1, (
        "city_props.place changed: expected exactly one occurrence of %r" % (_STOP_OLD,)
    )
    src = src.replace(_STOP_OLD, _STOP_NEW)

    if no_tanks:
        assert _TANK_OLD in src, "city_props.place changed: missing tank placement call"
        src = src.replace(_TANK_OLD, _TANK_NEW)

    for old, new in (extra_replaces or []):
        assert old in src, "city_props.place changed: missing replacement target %r" % (old,)
        src = src.replace(old, new)

    ns = dict(vars(city_props))
    exec(src, ns)
    city_props.place = ns["place"]

    if sign_words is not None:
        city_props.SIGN_WORDS[:] = list(sign_words)
    if sign_atlas is not None:
        city_props.sign_atlas = sign_atlas

    return city_props.place


def apply_palette(tints=None, glass=None):
    """Override city_mesh masonry/stucco TINTS and curtain-wall GLASS palettes."""
    import city_mesh as cm

    if tints is not None:
        cm.TINTS = np.asarray(tints, dtype=np.float64)
    if glass is not None:
        cm.GLASS = np.asarray(glass, dtype=np.float64)


def enable_left_hand(
    no_tanks=True,
    sign_words=None,
    sign_atlas=None,
    tints=None,
    glass=None,
    regenerate_signs=True,
    extra_prop_replaces=None,
):
    """One-call canonical LHD setup for any build_city.py city."""
    patch_lanes()
    place_fn = patch_props(
        no_tanks=no_tanks,
        sign_words=sign_words,
        sign_atlas=sign_atlas,
        extra_replaces=extra_prop_replaces,
    )
    apply_palette(tints=tints, glass=glass)
    if regenerate_signs:
        os.environ["SIGNS"] = "1"
    return place_fn


if __name__ == "__main__":
    import sys

    here = os.path.dirname(os.path.abspath(__file__))
    if here not in sys.path:
        sys.path.insert(0, here)
    fn1 = patch_lanes()
    fn2 = patch_lanes()  # verify idempotency
    assert fn1 is fn2
    p1 = patch_props(no_tanks=True)
    p2 = patch_props(no_tanks=True)  # verify idempotency
    assert callable(p1) and callable(p2)
    print("city_lhd self-test OK")
