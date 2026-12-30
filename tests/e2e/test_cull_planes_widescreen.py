'Widescreen: the planes that decide what is drawn are as wide as the picture, or enemies at the sides vanish (issue #60).'
from session import scenario


def test_cull_planes_widescreen():
    scenario(
        'cull_planes_widescreen',
        start={'level': 'Forbidden Mansion', 'skip_intro': True, 'seed': 1, 'settings': {}},
        steps=[
        ],
        checks=['f32:0x1E79B8 > -0.75'],
    )
