package com.midknightltd.delaydue.logic

sealed class ReadComparison<out Read>(val status: String, val needsPick: Boolean) {
    data class Agree<Read>(val read: Read) : ReadComparison<Read>("agree", false)
    data class Differ<Read>(val device: Read, val cloud: Read) : ReadComparison<Read>("differ", true)
    data class Pending<Read>(val read: Read) : ReadComparison<Read>("pending", false) {
        val message = "Second reader not run yet"
    }
}

fun <Read : Any> compareReads(device: Read, cloud: Read?, reasonClass: (Read) -> String): ReadComparison<Read> =
    when {
        cloud == null -> ReadComparison.Pending(device)
        reasonClass(device) == reasonClass(cloud) -> ReadComparison.Agree(device)
        else -> ReadComparison.Differ(device, cloud)
    }
