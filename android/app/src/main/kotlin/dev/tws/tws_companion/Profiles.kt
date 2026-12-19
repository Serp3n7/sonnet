package dev.tws.tws_companion

import android.content.Context
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.UUID

/**
 * Community device profiles (docs/PROFILE_FORMAT.md). Built-in profiles ship as Flutter assets in
 * assets/profiles/; user-imported ones are JSON files in filesDir/profiles/. No model-specific code lives here.
 */
data class CommandSpec(val feature: Int, val command: Int, val payload: String)

data class ReportSpec(val feature: Int, val command: Int, val type: String?, val prefix: ByteArray?, val offset: Int)

data class BatterySpec(
    val discover: CommandSpec?, // asks which batteries exist; its report's payload is the id list
    val discoverReport: ReportSpec?,
    val request: CommandSpec, // may contain {ids}: replaced by the discovered ids

    val pollSeconds: Int,
    val report: ReportSpec,
    val format: String,
    val map: Map<String, Int>, // left/right/case/single → id (id_level_pairs) or byte offset (offsets)
)

data class AncSpec(
    val modes: Map<String, Int>, // app mode name → device value
    val set: CommandSpec,
    val get: CommandSpec?,
    val reports: List<ReportSpec>,
)

sealed class TransportSpec {
    data class Rfcomm(val uuid: UUID) : TransportSpec()
    data class Ble(val service: UUID, val write: UUID, val notify: UUID) : TransportSpec()
}

data class Profile(
    val id: String,
    val brand: String,
    val name: String,
    val names: List<String>,
    val transport: TransportSpec,
    val codec: String, // gaia_v3 | raw
    val vendor: Int,
    val version: Int,
    val battery: BatterySpec?,
    val anc: AncSpec?,
    val images: Map<String, String>, // left/right/case/single → asset path under assets/profiles/ or data: URI
) {
    fun matches(btName: String?): Boolean {
        val n = btName?.lowercase() ?: return false
        return names.any { it.isNotBlank() && n.contains(it.lowercase()) }
    }
}

object Profiles {
    private const val TAG = "Profiles"
    val APP_MODES = listOf("off", "adaptive", "transparency", "deepAnc")
    val BATTERY_SLOTS = listOf("left", "right", "case", "single")

    private fun userDir(c: Context) = File(c.filesDir, "profiles").apply { mkdirs() }

    /** Built-in first, then user profiles; a user profile with the same id overrides the built-in one. */
    fun all(c: Context): List<Profile> {
        val byId = LinkedHashMap<String, Profile>()
        for (json in builtInJson(c)) parseOrNull(json)?.let { byId[it.id] = it }
        for (json in userJson(c)) parseOrNull(json)?.let { byId[it.id] = it }
        return byId.values.toList()
    }

    fun forDevice(c: Context, btName: String?): Profile? = all(c).firstOrNull { it.matches(btName) }

    fun builtInJson(c: Context): List<String> = try {
        val index = JSONObject(readAsset(c, "assets/profiles/index.json"))
        val files = index.getJSONArray("profiles")
        (0 until files.length()).map { readAsset(c, "assets/profiles/" + files.getString(it)) }
    } catch (e: Exception) {
        Log.w(TAG, "Built-in profiles unavailable: ${e.message}"); emptyList()
    }

    /** User profiles, oldest first, so the newest import is last (Dart previews it in demo mode). */
    fun userJson(c: Context): List<String> =
        userDir(c).listFiles { f -> f.extension == "json" }?.sortedBy { it.lastModified() }?.map { it.readText() } ?: emptyList()

    /** Same rule as the app: newest imported profile, otherwise the first built-in one. */
    fun demoProfile(c: Context): Profile? =
        userJson(c).lastOrNull()?.let { parseOrNull(it) } ?: builtInJson(c).firstOrNull()?.let { parseOrNull(it) }

    /** Validates and stores a user profile. Returns null on success or an error message. */
    fun saveUser(c: Context, json: String): String? {
        val p = try { parse(JSONObject(json)) } catch (e: Exception) { return e.message ?: "Invalid profile" }
        File(userDir(c), "${p.id}.json").writeText(json)
        return null
    }

    fun deleteUser(c: Context, id: String): Boolean = File(userDir(c), "$id.json").delete()

    // Flutter packs assets under flutter_assets/ inside the APK's assets.
    private fun readAsset(c: Context, path: String) =
        c.assets.open("flutter_assets/$path").bufferedReader().use { it.readText() }

    private fun parseOrNull(json: String) = try { parse(JSONObject(json)) } catch (e: Exception) {
        Log.w(TAG, "Skipping invalid profile: ${e.message}"); null
    }

    fun parse(o: JSONObject): Profile {
        require(o.optInt("schema") == 1) { "schema must be 1" }
        val id = o.getString("id")
        require(Regex("^[a-z0-9]+(-[a-z0-9]+)*$").matches(id)) { "id must be lowercase-with-dashes" }
        val names = o.getJSONObject("match").getJSONArray("names").strings()
        require(names.isNotEmpty()) { "match.names needs at least one name" }

        val t = o.getJSONObject("transport")
        val transport = when (t.getString("type")) {
            "rfcomm" -> TransportSpec.Rfcomm(UUID.fromString(t.getString("uuid")))
            "ble" -> TransportSpec.Ble(UUID.fromString(t.getString("service")), UUID.fromString(t.getString("write")), UUID.fromString(t.getString("notify")))
            else -> throw IllegalArgumentException("transport.type must be rfcomm or ble")
        }
        val codecObj = o.getJSONObject("codec")
        val codec = codecObj.getString("type")
        require(codec == "gaia_v3" || codec == "raw") { "codec.type must be gaia_v3 or raw" }

        val battery = o.optJSONObject("battery")?.let { b ->
            val format = b.getString("format")
            require(format == "id_level_pairs" || format == "offsets") { "battery.format must be id_level_pairs or offsets" }
            val mapObj = b.optJSONObject(if (format == "offsets") "offsets" else "ids") ?: JSONObject()
            val disc = b.optJSONObject("discover")
            BatterySpec(
                discover = disc?.let { command(it.getJSONObject("request"), codec) },
                discoverReport = disc?.let { report(it.getJSONObject("report"), codec) },
                request = command(b.getJSONObject("request"), codec),
                pollSeconds = b.optInt("pollSeconds", 60).coerceAtLeast(15),
                report = report(b.getJSONObject("report"), codec),
                format = format,
                map = BATTERY_SLOTS.filter { mapObj.has(it) }.associateWith { mapObj.getInt(it) },
            )
        }
        val anc = o.optJSONObject("anc")?.let { a ->
            val m = a.getJSONObject("modes")
            AncSpec(
                modes = APP_MODES.filter { m.has(it) }.associateWith { m.getInt(it) },
                set = command(a.getJSONObject("set"), codec),
                get = a.optJSONObject("get")?.let { command(it, codec) },
                reports = a.optJSONArray("reports")?.let { r -> (0 until r.length()).map { report(r.getJSONObject(it), codec) } } ?: emptyList(),
            )
        }
        return Profile(
            id = id,
            brand = o.optString("brand"),
            name = o.getString("name"),
            names = names,
            transport = transport,
            codec = codec,
            vendor = codecObj.optInt("vendor", 0x001D),
            version = codecObj.optInt("version", 1),
            battery = battery,
            anc = anc,
            images = o.optJSONObject("images")?.let { im -> BATTERY_SLOTS.filter { im.has(it) }.associateWith { im.getString(it) } } ?: emptyMap(),
        )
    }

    private fun command(o: JSONObject, codec: String) = if (codec == "raw")
        CommandSpec(0, 0, o.getString("hex").also { checkHex(it) })
    else CommandSpec(o.getInt("feature"), o.getInt("command"), o.optString("payload", "").also { checkHex(it) })

    private fun report(o: JSONObject, codec: String) = if (codec == "raw")
        ReportSpec(0, 0, null, hex(o.getString("prefix")), o.optInt("offset", 0))
    else ReportSpec(o.getInt("feature"), o.getInt("command"), o.optString("type").ifEmpty { null }, null, o.optInt("offset", 0))

    private fun checkHex(s: String) {
        val bare = s.replace("{mode}", "00").replace("{ids}", "").replace(" ", "")
        require(bare.length % 2 == 0 && bare.all { it.isDigit() || it.lowercaseChar() in 'a'..'f' }) { "invalid hex: $s" }
    }

    fun hex(s: String, mode: Int? = null, ids: ByteArray? = null): ByteArray {
        val idHex = ids?.joinToString("") { "%02x".format(it.toInt() and 0xFF) } ?: ""
        val bare = s.replace("{mode}", "%02x".format((mode ?: 0) and 0xFF)).replace("{ids}", idHex).replace(" ", "")
        return ByteArray(bare.length / 2) { bare.substring(it * 2, it * 2 + 2).toInt(16).toByte() }
    }

    /** Decodes a profile image (bundled asset or data: URI) for the home screen widget. */
    fun image(c: Context, profile: Profile?, slot: String): android.graphics.Bitmap? {
        val ref = profile?.images?.get(slot) ?: return null
        return try {
            val bytes = if (ref.startsWith("data:")) android.util.Base64.decode(ref.substringAfter(","), android.util.Base64.DEFAULT)
            else c.assets.open("flutter_assets/assets/profiles/$ref").use { it.readBytes() }
            android.graphics.BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
        } catch (e: Exception) { Log.w(TAG, "Image $slot unavailable: ${e.message}"); null }
    }

    fun byId(c: Context, id: String?): Profile? = id?.let { i -> all(c).firstOrNull { it.id == i } }

    private fun JSONArray.strings() = (0 until length()).map { getString(it) }
}
