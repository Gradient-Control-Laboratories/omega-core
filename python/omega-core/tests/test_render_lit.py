"""omega_core's lit render beyond the picture: a Camera placed by look_at, and the linear images written beside the PNG
(RenderBuffer). Standard library and pytest only."""

from __future__ import annotations

import math
from pathlib import Path

import pytest

import omega_core

# A ball of radius 10 at the origin, and a block standing apart from it on +x: two bodies.
TWO = "@scene(40)\nball = length(p) - 10.0;\nblk = box([20, -5, -5], [30, 5, 5]);\nreturn ball, blk;\n"


@pytest.fixture
def two(tmp_path: Path):
    (tmp_path / "two.gsl").write_text(TWO)
    with omega_core.Session() as gsl:
        yield gsl.document(tmp_path / "two.gsl")


def test_look_at_gives_a_right_handed_frame_facing_the_target() -> None:
    cam = omega_core.Camera.look_at((0, -100, 0), (0, 0, 0), fov=90, aspect=2)
    assert cam.fwd == pytest.approx((0, 1, 0))
    assert cam.right == pytest.approx((1, 0, 0))
    assert cam.up == pytest.approx((0, 0, 1))
    assert cam.tan_fov == pytest.approx((2, 1))  # tan(45 degrees), twice as wide
    assert not cam.ortho
    flat = omega_core.Camera.look_at((0, -100, 0), (0, 0, 0), half_height=20, aspect=1.5)
    assert flat.ortho and flat.tan_fov == pytest.approx((30, 20))


def test_buffers_say_which_body_each_pixel_shows_and_how_far(two, tmp_path: Path) -> None:
    w, h = 64, 32
    cam = omega_core.Camera.look_at((10, -100, 0), (10, 0, 0), half_height=16, aspect=w / h)
    pic = two.render(tmp_path / "two.png", width=w, height=h, camera=cam, extent=40, buffers=["depth", "body"])
    assert dict(pic.bodies) == {"ball": 1, "blk": 2}
    depth, body = pic.buffers
    assert (depth.name, depth.format, depth.components, depth.size) == ("depth", "float32", 1, (w, h))
    assert (body.name, body.format, body.dtype) == ("body", "int32", "<i4")
    assert Path(depth.path).name == "two.depth.raw"
    ids, far = body.read(), depth.read()
    assert len(ids) == len(far) == w * h

    # 1 mm a pixel, the image centred on x = 10: the pixel (ix, iy) looks along +y at world (x, z) of its centre.
    def pixel(ix: int, iy: int):
        return iy * w + ix, 10 + (ix + 0.5 - w / 2), h / 2 - (iy + 0.5)

    i, x, z = pixel(22, 15)  # on the ball: its front is 100 - sqrt(100 - x² - z²) from the image plane
    assert ids[i] == 1 and far[i] == pytest.approx(100 - math.sqrt(100 - x * x - z * z), abs=0.5)
    i, x, z = pixel(47, 15)  # on the block: its face at y = -5 is 95 mm away
    assert 20 < x < 30 and ids[i] == 2 and far[i] == pytest.approx(95, abs=0.5)
    i, x, z = pixel(32, 1)  # above both: nothing
    assert ids[i] == 0 and far[i] == 0


def test_each_view_has_its_own_buffers(two, tmp_path: Path) -> None:
    pic = two.render(tmp_path / "views.png", views="iso,top", width=24, height=16, buffers="rgb")
    assert [(b.view, Path(b.path).name) for b in pic.buffers] == [(1, "views.1.rgb.raw"), (2, "views.2.rgb.raw")]
    rgb = pic.buffers[0].read()
    assert len(rgb) == 24 * 16 * 3
    assert max(rgb) > 0 and all(math.isfinite(v) for v in rgb)


def test_a_camera_with_views_is_refused(two, tmp_path: Path) -> None:
    cam = omega_core.Camera.look_at((0, -100, 0), (0, 0, 0))
    with pytest.raises(ValueError):
        two.render(tmp_path / "x.png", views="top", camera=cam, extent=40)
    with pytest.raises(omega_core.EvalError, match="needs extent"):
        two.render(tmp_path / "x.png", camera=cam)
