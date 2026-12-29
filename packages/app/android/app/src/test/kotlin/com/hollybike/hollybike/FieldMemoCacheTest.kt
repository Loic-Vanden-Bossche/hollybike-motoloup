package com.hollybike.hollybike

import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class FieldMemoCacheTest {
    @get:Rule val folder = TemporaryFolder()

    @Test
    fun replacingOrClosingAMemoDiscardsItsTemporaryCopy() {
        val cache = FieldMemoCache(folder.root)
        val first = cache.open()
        val second = cache.open()
        assertFalse(first.exists())
        assertTrue(second.exists())
        cache.clear()
        cache.clear()
        assertFalse(second.exists())
        assertNull(cache.current)
    }

    @Test
    fun afterProcessDeathOnlyUnfinishedFieldMemosAreRemoved() {
        val outside = folder.newFile("memo-original.m4a")
        val interrupted = FieldMemoCache(folder.root).open()
        val other = interrupted.resolveSibling("other.m4a").also { it.writeText("other") }
        FieldMemoCache(folder.root)
        assertFalse(interrupted.exists())
        assertTrue(outside.exists())
        assertTrue(other.exists())
    }
}
