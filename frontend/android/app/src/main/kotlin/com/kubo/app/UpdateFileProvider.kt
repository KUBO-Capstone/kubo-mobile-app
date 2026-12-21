package com.kubo.app

import androidx.core.content.FileProvider

// Hands a downloaded update to Android's installer (MainActivity's
// kubo/app_update channel). A class of its own so it cannot clash with a
// plugin's provider; the folder it shares is res/xml/update_paths.xml.
class UpdateFileProvider : FileProvider()
