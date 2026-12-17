package hollybike.api.utils

import java.io.OutputStream

fun OutputStream.writeCsvRow(vararg fields: Any?) {
	val row = fields.joinToString(",") { field ->
		val value = field?.toString().orEmpty()
		if (value.any { it in ",\"\r\n" }) {
			"\"" + value.replace("\"", "\"\"") + "\""
		} else value
	}
	write((row + "\r\n").toByteArray(Charsets.UTF_8))
}
