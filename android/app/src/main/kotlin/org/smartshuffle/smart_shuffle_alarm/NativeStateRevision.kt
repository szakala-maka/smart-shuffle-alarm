package org.smartshuffle.smart_shuffle_alarm

import org.json.JSONObject

/** Optimistic publication guard. AlarmEngine additionally serializes disk and OS access. */
internal object NativeStateRevision {
    fun current(state: JSONObject): Long = state.optLong("nativeRevision", 0L)

    /** Check before validation or mutation, so a stale caller has no side effects. */
    fun publish(state: JSONObject, arguments: Map<*, *>, mutation: () -> Unit): Boolean = synchronized(state) {
        val expected = arguments["expectedRevision"]
        require(expected == null || (expected is Int || expected is Long) && (expected as Number).toLong() >= 0) {
            "expectedRevision must be a nonnegative integer"
        }
        if (expected != null && (expected as Number).toLong() != current(state)) return@synchronized false
        mutation()
        advance(state)
        true
    }

    /** OS registration diagnostics and journal acknowledgements are not selection transitions. */
    fun snapshot(state: JSONObject): Any? = codecValue(JSONObject().also { copy ->
        for (name in state.keys()) {
            if (name !in setOf("nativeRevision", "osSchedules", "schedulingErrors")) copy.put(name, state.get(name))
        }
    })

    fun advanceIfChanged(state: JSONObject, before: Any?): Boolean {
        if (snapshot(state) == before) return false
        advance(state)
        return true
    }

    private fun advance(state: JSONObject) {
        state.put("nativeRevision", Math.addExact(current(state), 1L))
    }
}
