package com.midknightltd.delaydue.logic

private const val SHELL_ID = "com.midknightltd." + "hybrid" + "shell"

internal fun isShell(appId: String?): Boolean = appId == SHELL_ID
