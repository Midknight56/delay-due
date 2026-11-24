package com.midknightltd.delaydue.ui

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

// Chips (boards of 24 Nov 2026): a chip with a fill draws no edge; a chip with no fill of its own sits on the surface
// with a 2 dp line edge (line is checked at 3:1 on every surface). An app makes its status chips edged with
// Tokens.plainChipEdged.
class ChipLookTest {
    private val p = Palette.default

    @Test fun filledChipsHaveNoEdge() {
        for (kind in listOf(ChipKind.Device, ChipKind.Cloud, ChipKind.Waiting, ChipKind.Error, ChipKind.Plain)) {
            assertNull(chipLook(kind, p, plainEdged = false).edge, kind.name)
        }
    }

    @Test fun anEdgedChipHasTheSurfaceFillAndALineEdge() {
        val look = chipLook(ChipKind.Edge, p, plainEdged = false)
        assertEquals(p.surface, look.fill)
        assertEquals(p.text, look.text)
        assertEquals(p.line, look.edge)
    }

    @Test fun thePlainStatusChipCanBeEdgedByTheApp() {
        val look = chipLook(ChipKind.Plain, p, plainEdged = true)
        assertEquals(p.surface, look.fill)
        assertEquals(p.line, look.edge)
    }
}
