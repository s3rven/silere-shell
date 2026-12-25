pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris

// media keys on the player the bar shows, which playerctl's own pick need not be; a pause from here keeps the track
// up as the bar's button does, where one through playerctl folded it 15 s later. Media is built on the first call,
// but the player list is watched from the start: built by that call, it was still empty and the first key did nothing
Singleton {
    id: root

    readonly property bool armed: Mpris.players !== null

    function run(verb: string): string {
        if (!Media.player) return "no player"
        if (verb === "next") {
            if (!Media.canGoNext) return "no next track"
            Media.next()
        } else if (verb === "previous") {
            if (!Media.canGoPrevious) return "no previous track"
            Media.previous()
        } else {
            if (!Media.canTogglePlaying) return "the player takes no play or pause"
            Media.togglePlay()
        }
        return "ok"
    }

    IpcHandler {
        target: "media"

        function playPause(): string { return root.run("playPause") }
        // every player, before a sleep the idle daemon starts
        function pause(): string { Audio.pauseForSleep(); return "ok" }
        function next(): string { return root.run("next") }
        function previous(): string { return root.run("previous") }
    }
}
