package com.example.expense_tracker

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var thaiOcrChannel: MethodChannel? = null
    private var updateChannel: MethodChannel? = null
    private var exportChannel: MethodChannel? = null
    private var exporter: FileExporter? = null
    private var widgetChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // Opened from a widget button: remember which, for the app to ask.
        if (savedInstanceState == null) SummaryWidget.noteLaunch(intent)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        SummaryWidget.noteLaunch(intent)
        super.onNewIntent(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        thaiOcrChannel = ThaiSlipTextRecognizer.register(
            applicationContext,
            flutterEngine.dartExecutor.binaryMessenger,
        )
        updateChannel = UpdateInstaller.register(
            applicationContext,
            flutterEngine.dartExecutor.binaryMessenger,
        )
        val (channel, files) = FileExporter.register(
            this,
            flutterEngine.dartExecutor.binaryMessenger,
        )
        exportChannel = channel
        exporter = files
        widgetChannel = SummaryWidget.register(
            applicationContext,
            flutterEngine.dartExecutor.binaryMessenger,
        )
    }

    @Deprecated("Activity results still arrive here for FlutterActivity")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (exporter?.onActivityResult(requestCode, resultCode, data) == true) return
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        thaiOcrChannel?.setMethodCallHandler(null)
        thaiOcrChannel = null
        updateChannel?.setMethodCallHandler(null)
        updateChannel = null
        exportChannel?.setMethodCallHandler(null)
        exportChannel = null
        exporter = null
        widgetChannel?.setMethodCallHandler(null)
        widgetChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
