package org.smartshuffle.smart_shuffle_alarm

import org.json.JSONArray
import org.json.JSONObject

internal fun JSONArray.objects(): List<JSONObject> =
    (0 until length()).mapNotNull { optJSONObject(it) }
internal fun JSONArray.strings(): List<String> =
    (0 until length()).mapNotNull { optString(it).takeIf { value -> value.isNotBlank() } }
internal fun JSONObject.array(key: String): JSONArray = optJSONArray(key) ?: JSONArray()
internal fun JSONObject.copyJson(): JSONObject = JSONObject(toString())
internal fun jsonArray(values: Collection<*>): JSONArray = JSONArray(values)
internal fun JSONObject.nullableInt(key: String): Int? =
    if (!has(key) || isNull(key)) null else getInt(key)

/** MethodChannel only accepts codec values, never org.json objects. */
internal fun codecValue(value: Any?): Any? = when (value) {
    null, JSONObject.NULL -> null
    is JSONObject -> value.keys().asSequence().associateWith { codecValue(value.opt(it)) }
    is JSONArray -> (0 until value.length()).map { codecValue(value.opt(it)) }
    else -> value
}
