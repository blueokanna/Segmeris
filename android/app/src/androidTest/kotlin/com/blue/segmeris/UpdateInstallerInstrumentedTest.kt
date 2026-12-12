package com.blue.segmeris

import android.content.pm.PackageManager
import androidx.core.content.FileProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.filters.SdkSuppress
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class UpdateInstallerInstrumentedTest {
    private val context get() = InstrumentationRegistry.getInstrumentation().targetContext

    @Test
    fun providerExposesOnlyTheUpdateCache() {
        val authority = "${context.packageName}.updates"
        val provider = requireNotNull(context.packageManager.resolveContentProvider(authority, 0))
        assertFalse(provider.exported)
        assertTrue(provider.grantUriPermissions)
        val staging = File(context.cacheDir, "segmeris-updates/release-${System.nanoTime()}")
        assertTrue(staging.mkdirs())
        try {
            val archive = File(staging, "update.apk")
            val bytes = byteArrayOf(1, 2, 3)
            archive.writeBytes(bytes)
            val uri = FileProvider.getUriForFile(context, authority, archive)
            assertEquals("content", uri.scheme)
            assertArrayEquals(bytes, context.contentResolver.openInputStream(uri)!!.use { it.readBytes() })
            assertThrows(IllegalArgumentException::class.java) {
                FileProvider.getUriForFile(context, authority, File(staging, "../../private.apk"))
            }
        } finally {
            staging.deleteRecursively()
        }
    }

    @Test
    @SdkSuppress(minSdkVersion = 28)
    @Suppress("DEPRECATION")
    fun signedArchiveMustMatchIdentityAndIncreaseTheBuildNumber() {
        val manager = context.packageManager
        val flags = PackageManager.GET_SIGNING_CERTIFICATES
        val installed = manager.getPackageInfo(context.packageName, flags)
        val archive = requireNotNull(manager.getPackageArchiveInfo(context.applicationInfo.sourceDir, flags))
        val name = requireNotNull(archive.versionName)
        val build = archive.longVersionCode
        fun verify() = UpdatePackageVerifier.checkIdentity(installed, archive, name, build)

        assertThrows(IllegalArgumentException::class.java) { verify() }
        installed.setLongVersionCode(build - 1)
        verify()
        assertThrows(IllegalArgumentException::class.java) {
            UpdatePackageVerifier.checkIdentity(installed, archive, name, build + 1)
        }
        assertThrows(IllegalArgumentException::class.java) {
            UpdatePackageVerifier.checkIdentity(installed, archive, "$name-other", build)
        }
        archive.packageName = "com.example.another"
        assertThrows(IllegalArgumentException::class.java) { verify() }
        archive.packageName = installed.packageName
        archive.signingInfo = null
        assertThrows(IllegalArgumentException::class.java) { verify() }
    }
}
