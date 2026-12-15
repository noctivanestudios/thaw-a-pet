"""Camera distance for the square card audits. Inputs are in Roblox axes."""

from itertools import product
from math import hypot, radians, tan

FOV = 40.0


def card_distance(extents, direction):
    """Mirror PetDisplay.frame's centered box fit, including perspective depth."""
    length = hypot(*direction)
    x, y, z = (v / length for v in direction)
    horizontal = hypot(x, z)
    # The card cameras never look vertically. Right = world up cross direction.
    rx, rz = z / horizontal, -x / horizontal
    slope = tan(radians(FOV / 2))
    need = 0.0
    for a, b, c in product(*[(-v / 2, v / 2) for v in extents]):
        depth = a * x + b * y + c * z
        right = a * rx + c * rz
        up = a * y * rz + b * horizontal - c * y * rx
        need = max(need, depth + max(abs(right), abs(up)) / slope)
    return need * 1.08
