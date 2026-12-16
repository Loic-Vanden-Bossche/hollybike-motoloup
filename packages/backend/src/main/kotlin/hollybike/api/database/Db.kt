/*
  Hollybike API Kotlin KTor Graalvm application
  Made by MacaronFR (Denis TURBIEZ) and Loïc Vanden Bossche
*/
package hollybike.api.database

import hollybike.api.conf
import hollybike.api.isCloud
import hollybike.api.isTestEnv
import io.ktor.server.application.*
import liquibase.Scope
import liquibase.UpdateSummaryEnum
import liquibase.command.CommandScope
import liquibase.command.core.UpdateCommandStep
import liquibase.command.core.helpers.DbUrlConnectionArgumentsCommandStep
import liquibase.command.core.helpers.ShowSummaryArgument
import liquibase.database.DatabaseFactory
import liquibase.database.jvm.JdbcConnection
import liquibase.ui.ConsoleUIService
import org.jetbrains.exposed.v1.core.DatabaseConfig
import org.jetbrains.exposed.v1.jdbc.Database
import org.postgresql.util.PSQLException
import java.io.OutputStream
import java.io.PrintStream
import java.sql.Connection

fun Application.configureDatabase(): Database? {
	log.info("Configuring Database")
	with(attributes.conf.db) {
		return try {
			Database.connect(
				url = url,
				user = username,
				password = password,
				driver = "org.postgresql.Driver",
				databaseConfig = DatabaseConfig {
					keepLoadedReferencesOutOfTransaction = true
				}
			).apply {
				(connector().connection as Connection).use { connection ->
					runMigration(developmentMode, isCloud, isTestEnv, connection)
				}
			}
		}catch (e: PSQLException) {
			log.error(e.message)
			null
		}
	}
}

fun runMigration(isDev: Boolean, isCloud: Boolean, isTestEnv: Boolean, connection: Connection) {
	val changelog = "/liquibase-changelog.sql"
	val context = (if (isDev && !isTestEnv) "dev," else "") +
		(if (isTestEnv) "test," else "") +
		(if (isCloud) "cloud" else "premise")

	val db = DatabaseFactory.getInstance().findCorrectDatabaseImplementation(JdbcConnection(connection))
	fun executeUpdate() {
		CommandScope("update").apply {
			addArgumentValue(UpdateCommandStep.CHANGELOG_FILE_ARG, changelog)
			addArgumentValue(DbUrlConnectionArgumentsCommandStep.DATABASE_ARG, db)
			addArgumentValue(UpdateCommandStep.CONTEXTS_ARG, context)
			addArgumentValue(ShowSummaryArgument.SHOW_SUMMARY, UpdateSummaryEnum.OFF)
		}.execute()
	}

	if (isTestEnv) {
		val silentUi = ConsoleUIService().apply {
			setOutputStream(PrintStream(OutputStream.nullOutputStream()))
			setErrorStream(PrintStream(OutputStream.nullOutputStream()))
			setAllowPrompt(false)
		}

		Scope.child(mapOf(Scope.Attr.ui.name to silentUi)) {
			executeUpdate()
		}
	} else {
		executeUpdate()
	}
}


