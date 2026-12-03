"""Pack / unpack named bit fields, described as (name, low bit, width) tuples."""


def unpack(fields, word):
    """Packed word -> {name: value}."""
    return {name: (word >> lo) & ((1 << bits) - 1) for name, lo, bits in fields}


def pack(fields, values):
    """{name: value} -> packed word (inverse of unpack)."""
    word = 0
    for name, lo, bits in fields:
        word |= (int(values[name]) & ((1 << bits) - 1)) << lo
    return word