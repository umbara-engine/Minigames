"""The course: four holes laid out from the Minigolf Kit's tiles.

Each tile is (piece, column, row, turn, level):
- piece: the kit's model (Assets/Models/Minigolf/<piece>.glb);
- column, row: its cell, columns growing east (+X), rows growing south (+Z), each cell
  TILE meters across;
- turn: degrees about Y (0, 90, 180, 270; positive turns left, so a piece's +Z side ends up
  on +X at 90);
- level: how high its base sits, in the kit's units (0.25: a ramp-medium's rise).

The kit's pieces, in their own space: `straight` runs along Z; `end` is closed at +Z;
`hole-round` has its cup in the middle and is closed (round) at +Z; `corner` and
`round-corner-a` join their -X and -Z sides; `side` has a wall on +X; `walls-to-open` is a
field's edge where a lane comes in from -Z; `ramp-medium` climbs 0.25 from -Z to +Z.
"""

# Meters a tile is across (the kit's tiles are 1 unit; the whole course is scaled by this).
TILE = 2.0

HOLES = [
    {
        "name": "Warm-Up Lane",
        "par": 2,
        "origin": (0.0, 0.0),
        "tee": (0, 4),
        "cup": (0, 0),
        "tiles": [
            ("hole-round", 0, 0, 180, 0),
            ("straight", 0, 1, 0, 0),
            ("bump-walls", 0, 2, 0, 0),
            ("straight", 0, 3, 0, 0),
            ("end", 0, 4, 0, 0),
        ],
    },
    {
        "name": "Windmill Way",
        "par": 3,
        "origin": (10.0, 0.0),
        "tee": (0, 3),
        "cup": (3, 0),
        "tiles": [
            ("end", 0, 3, 0, 0),
            ("straight", 0, 2, 0, 0),
            ("straight", 0, 1, 0, 0),
            ("round-corner-a", 0, 0, 180, 0),
            ("windmill", 1, 0, 90, 0),
            ("straight", 2, 0, 90, 0),
            ("hole-round", 3, 0, 90, 0),
        ],
    },
    {
        "name": "Castle Hill",
        "par": 3,
        "origin": (24.0, 0.0),
        "tee": (0, 5),
        "cup": (2, 0),
        "tiles": [
            ("end", 0, 5, 0, 0),
            ("straight", 0, 4, 0, 0),
            ("ramp-medium", 0, 3, 180, 0),
            ("castle", 0, 2, 0, 0.25),
            ("ramp-medium", 0, 1, 0, 0),
            ("round-corner-a", 0, 0, 180, 0),
            ("obstacle-block", 1, 0, 90, 0),
            ("hole-round", 2, 0, 90, 0),
        ],
    },
    {
        "name": "Diamond Green",
        "par": 3,
        "origin": (36.0, -2.0),
        "tee": (1, 5),
        "cup": (1, 1),
        "tiles": [
            ("corner", 0, 0, 180, 0),
            ("side", 1, 0, 90, 0),
            ("corner", 2, 0, 90, 0),
            ("side", 0, 1, 180, 0),
            ("hole-open", 1, 1, 0, 0),
            ("side", 2, 1, 0, 0),
            ("side", 0, 2, 180, 0),
            ("obstacle-diamond", 1, 2, 0, 0),
            ("side", 2, 2, 0, 0),
            ("corner", 0, 3, 270, 0),
            ("walls-to-open", 1, 3, 180, 0),
            ("corner", 2, 3, 0, 0),
            ("straight", 1, 4, 0, 0),
            ("end", 1, 5, 0, 0),
        ],
    },
]
