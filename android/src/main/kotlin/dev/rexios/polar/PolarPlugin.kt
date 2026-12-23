package dev.rexios.polar

import android.content.Context
import android.os.Handler
import android.os.Looper
import androidx.lifecycle.Lifecycle.Event
import androidx.lifecycle.LifecycleEventObserver
import com.google.gson.GsonBuilder
import com.google.gson.JsonDeserializationContext
import com.google.gson.JsonDeserializer
import com.google.gson.JsonElement
import com.google.gson.JsonPrimitive
import com.google.gson.JsonSerializationContext
import com.google.gson.JsonSerializer
import com.polar.androidcommunications.api.ble.model.DisInfo
import com.polar.androidcommunications.api.ble.model.gatt.client.ChargeState
import com.polar.sdk.api.PolarBleApi
import com.polar.sdk.api.PolarBleApi.PolarBleSdkFeature
import com.polar.sdk.api.PolarBleApi.PolarDeviceDataType
import com.polar.sdk.api.PolarBleApiCallback
import com.polar.sdk.api.PolarBleApiDefaultImpl
import com.polar.sdk.api.PolarBleDisconnectInfo
import com.polar.sdk.api.PolarH10OfflineExerciseApi.RecordingInterval
import com.polar.sdk.api.PolarH10OfflineExerciseApi.SampleType
import com.polar.sdk.api.model.LedConfig
import com.polar.sdk.api.model.PolarDeviceInfo
import com.polar.sdk.api.model.PolarExerciseEntry
import com.polar.sdk.api.model.PolarFirstTimeUseConfig
import com.polar.sdk.api.model.PolarHealthThermometerData
import com.polar.sdk.api.model.PolarSensorSetting
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.embedding.engine.plugins.lifecycle.FlutterLifecycleAdapter
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.EventChannel.EventSink
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.toList
import kotlinx.coroutines.launch
import java.lang.reflect.Type
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.ZoneOffset
import java.util.UUID

object LocalDateTimeSerializer : JsonDeserializer<LocalDateTime>, JsonSerializer<LocalDateTime> {
    override fun deserialize(
        json: JsonElement?,
        typeOfT: Type?,
        context: JsonDeserializationContext?,
    ): LocalDateTime =
        Instant
            .ofEpochMilli(json?.asJsonPrimitive?.asLong ?: 0)
            .atZone(ZoneOffset.UTC)
            .toLocalDateTime()

    override fun serialize(
        src: LocalDateTime?,
        typeOfSrc: Type?,
        context: JsonSerializationContext?,
    ): JsonElement =
        JsonPrimitive(
            src?.toInstant(ZoneOffset.UTC)?.toEpochMilli() ?: 0,
        )
}

private fun runOnUiThread(runnable: () -> Unit) {
    Handler(Looper.getMainLooper()).post { runnable() }
}

private fun <T> CoroutineScope.collectToSink(
    flow: Flow<T>,
    events: EventSink,
): Job =
    launch {
        try {
            flow.collect { events.success(gson.toJson(it)) }
            events.endOfStream()
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            events.error(e.toString(), e.message, null)
        }
    }

private val gson =
    GsonBuilder()
        .registerTypeAdapter(LocalDateTime::class.java, LocalDateTimeSerializer)
        .registerTypeAdapter(
            LocalDate::class.java,
            JsonSerializer<LocalDate> { src, _, _ -> JsonPrimitive(src.toString()) },
        ).registerTypeAdapter(
            LocalTime::class.java,
            JsonSerializer<LocalTime> { src, _, _ ->
                JsonPrimitive(src.toNanoOfDay() / 1_000_000L)
            },
        ).create()

private var wrapperInternal: PolarWrapper? = null
private val wrapper: PolarWrapper
    get() = wrapperInternal!!

/** PolarPlugin */
class PolarPlugin :
    FlutterPlugin,
    MethodCallHandler,
    EventChannel.StreamHandler,
    ActivityAware {
    // Binary messenger for dynamic EventChannel registration
    private lateinit var messenger: BinaryMessenger

    // Method channel
    private lateinit var methodChannel: MethodChannel

    // Event channel
    private lateinit var eventChannel: EventChannel

    // Search channel
    private lateinit var searchChannel: EventChannel

    // Context
    private lateinit var context: Context

    // Streaming channels
    private val streamingChannels = mutableMapOf<String, StreamingChannel>()

    // Coroutine scope for SDK calls and flows
    private lateinit var scope: CoroutineScope

    override fun onAttachedToEngine(flutterPluginBinding: FlutterPlugin.FlutterPluginBinding) {
        messenger = flutterPluginBinding.binaryMessenger

        methodChannel = MethodChannel(flutterPluginBinding.binaryMessenger, "polar/methods")
        methodChannel.setMethodCallHandler(this)

        eventChannel = EventChannel(flutterPluginBinding.binaryMessenger, "polar/events")
        eventChannel.setStreamHandler(this)

        searchChannel = EventChannel(flutterPluginBinding.binaryMessenger, "polar/search")
        searchChannel.setStreamHandler(searchHandler)

        context = flutterPluginBinding.applicationContext
        scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        methodChannel.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
        searchChannel.setStreamHandler(null)
        streamingChannels.values.forEach { it.dispose() }
        shutDown()
        scope.cancel()
    }

    private fun initApi() {
        if (wrapperInternal == null) {
            wrapperInternal = PolarWrapper(context)
        }
    }

    override fun onMethodCall(
        call: MethodCall,
        result: Result,
    ) {
        initApi()

        when (call.method) {
            "shutDown" -> {
                shutDown()
                result.success(null)
            }

            "connectToDevice" -> {
                wrapper.api.connectToDevice(call.arguments as String)
                result.success(null)
            }

            "disconnectFromDevice" -> {
                wrapper.api.disconnectFromDevice(call.arguments as String)
                result.success(null)
            }

            "getAvailableOnlineStreamDataTypes" -> {
                getAvailableOnlineStreamDataTypes(call, result)
            }

            "getAvailableHrServiceDataTypes" -> {
                getAvailableHrServiceDataTypes(call, result)
            }

            "requestStreamSettings" -> {
                requestStreamSettings(call, result)
            }

            "createStreamingChannel" -> {
                createStreamingChannel(call, result)
            }

            "startRecording" -> {
                startRecording(call, result)
            }

            "stopRecording" -> {
                stopRecording(call, result)
            }

            "requestRecordingStatus" -> {
                requestRecordingStatus(call, result)
            }

            "listExercises" -> {
                listExercises(call, result)
            }

            "fetchExercise" -> {
                fetchExercise(call, result)
            }

            "removeExercise" -> {
                removeExercise(call, result)
            }

            "setLedConfig" -> {
                setLedConfig(call, result)
            }

            "doFactoryReset" -> {
                doFactoryReset(call, result)
            }

            "enableSdkMode" -> {
                enableSdkMode(call, result)
            }

            "disableSdkMode" -> {
                disableSdkMode(call, result)
            }

            "isSdkModeEnabled" -> {
                isSdkModeEnabled(call, result)
            }

            "doFirstTimeUse" -> {
                doFirstTimeUse(call, result)
            }

            "isFtuDone" -> {
                isFtuDone(call, result)
            }

            "get247HrSamples" -> {
                get247HrSamples(call, result)
            }

            else -> {
                result.notImplemented()
            }
        }
    }

    override fun onListen(
        arguments: Any?,
        events: EventSink,
    ) {
        initApi()
        wrapper.addSink(arguments as Int, events)
    }

    override fun onCancel(arguments: Any?) {
        val id = arguments as? Int ?: return
        wrapper.removeSink(id)
    }

    private val searchHandler =
        object : EventChannel.StreamHandler {
            private var searchJob: Job? = null

            override fun onListen(
                arguments: Any?,
                events: EventSink,
            ) {
                initApi()

                searchJob?.cancel()
                searchJob = scope.collectToSink(wrapper.api.searchForDevice(), events)
            }

            override fun onCancel(arguments: Any?) {
                dispose()
            }

            fun dispose() {
                searchJob?.cancel()
                searchJob = null
            }
        }

    private fun createStreamingChannel(
        call: MethodCall,
        result: Result,
    ) {
        val arguments = call.arguments as List<*>
        val name = arguments[0] as String
        val identifier = arguments[1] as String
        val feature = gson.fromJson(arguments[2] as String, PolarDeviceDataType::class.java)

        if (streamingChannels[name] == null) {
            streamingChannels[name] =
                StreamingChannel(messenger, name, wrapper.api, identifier, feature, scope)
        }

        result.success(null)
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        val lifecycle = FlutterLifecycleAdapter.getActivityLifecycle(binding)
        lifecycle.addObserver(
            LifecycleEventObserver { _, event ->
                when (event) {
                    Event.ON_RESUME -> {
                        wrapperInternal?.api?.foregroundEntered()
                    }

                    Event.ON_DESTROY -> {
                        shutDown()
                    }

                    else -> {}
                }
            },
        )
    }

    override fun onDetachedFromActivityForConfigChanges() {}

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {}

    override fun onDetachedFromActivity() {}

    private fun shutDown() {
        streamingChannels.values.forEach { it.dispose() }
        streamingChannels.clear()
        searchHandler.dispose()
        if (wrapperInternal != null) {
            try {
                wrapper.api.shutDown()
            } catch (_: Exception) {
            }
            wrapperInternal = null
        }
    }

    private fun getAvailableOnlineStreamDataTypes(
        call: MethodCall,
        result: Result,
    ) {
        val identifier = call.arguments as String

        launchMethod(result) {
            gson.toJson(wrapper.api.getAvailableOnlineStreamDataTypes(identifier))
        }
    }

    private fun getAvailableHrServiceDataTypes(
        call: MethodCall,
        result: Result,
    ) {
        val identifier = call.arguments as String

        launchMethod(result) {
            gson.toJson(wrapper.api.getAvailableHRServiceDataTypes(identifier))
        }
    }

    private fun requestStreamSettings(
        call: MethodCall,
        result: Result,
    ) {
        val arguments = call.arguments as List<*>
        val identifier = arguments[0] as String
        val feature = gson.fromJson(arguments[1] as String, PolarDeviceDataType::class.java)

        launchMethod(result) {
            gson.toJson(wrapper.api.requestStreamSettings(identifier, feature))
        }
    }

    private fun startRecording(
        call: MethodCall,
        result: Result,
    ) {
        val arguments = call.arguments as List<*>
        val identifier = arguments[0] as String
        val exerciseId = arguments[1] as String
        val interval = gson.fromJson(arguments[2] as String, RecordingInterval::class.java)
        val sampleType = gson.fromJson(arguments[3] as String, SampleType::class.java)

        launchMethod(result) {
            wrapper.api.startRecording(identifier, exerciseId, interval, sampleType)
        }
    }

    private fun stopRecording(
        call: MethodCall,
        result: Result,
    ) {
        val identifier = call.arguments as String

        launchMethod(result) { wrapper.api.stopRecording(identifier) }
    }

    private fun requestRecordingStatus(
        call: MethodCall,
        result: Result,
    ) {
        val identifier = call.arguments as String

        launchMethod(result) {
            val status = wrapper.api.requestRecordingStatus(identifier)
            listOf(status.ongoing, status.entryId)
        }
    }

    private fun listExercises(
        call: MethodCall,
        result: Result,
    ) {
        val identifier = call.arguments as String

        launchMethod(result) {
            wrapper.api
                .listExercises(identifier)
                .map(gson::toJson)
                .toList()
        }
    }

    private fun fetchExercise(
        call: MethodCall,
        result: Result,
    ) {
        val arguments = call.arguments as List<*>
        val identifier = arguments[0] as String
        val entry = gson.fromJson(arguments[1] as String, PolarExerciseEntry::class.java)

        launchMethod(result) {
            gson.toJson(wrapper.api.fetchExercise(identifier, entry))
        }
    }

    private fun removeExercise(
        call: MethodCall,
        result: Result,
    ) {
        val arguments = call.arguments as List<*>
        val identifier = arguments[0] as String
        val entry = gson.fromJson(arguments[1] as String, PolarExerciseEntry::class.java)

        launchMethod(result) { wrapper.api.removeExercise(identifier, entry) }
    }

    private fun setLedConfig(
        call: MethodCall,
        result: Result,
    ) {
        val arguments = call.arguments as List<*>
        val identifier = arguments[0] as String
        val config = gson.fromJson(arguments[1] as String, LedConfig::class.java)

        launchMethod(result) { wrapper.api.setLedConfig(identifier, config) }
    }

    private fun doFactoryReset(
        call: MethodCall,
        result: Result,
    ) {
        val identifier = call.arguments as String
        launchMethod(result) { wrapper.api.doFactoryReset(identifier) }
    }

    private fun enableSdkMode(
        call: MethodCall,
        result: Result,
    ) {
        val identifier = call.arguments as String
        launchMethod(result) { wrapper.api.enableSDKMode(identifier) }
    }

    private fun disableSdkMode(
        call: MethodCall,
        result: Result,
    ) {
        val identifier = call.arguments as String
        launchMethod(result) { wrapper.api.disableSDKMode(identifier) }
    }

    private fun isSdkModeEnabled(
        call: MethodCall,
        result: Result,
    ) {
        val identifier = call.arguments as String
        launchMethod(result) { wrapper.api.isSDKModeEnabled(identifier) }
    }

    private fun doFirstTimeUse(
        call: MethodCall,
        result: Result,
    ) {
        val arguments = call.arguments as List<*>
        val identifier = arguments[0] as String
        val ftuConfig = gson.fromJson(arguments[1] as String, PolarFirstTimeUseConfig::class.java)

        launchMethod(result) { wrapper.api.doFirstTimeUse(identifier, ftuConfig) }
    }

    private fun isFtuDone(
        call: MethodCall,
        result: Result,
    ) {
        val identifier = call.arguments as String

        launchMethod(result) { wrapper.api.isFtuDone(identifier) }
    }

    private fun get247HrSamples(
        call: MethodCall,
        result: Result,
    ) {
        val arguments = call.arguments as List<*>
        val identifier = arguments[0] as String
        val fromDate =
            Instant
                .ofEpochMilli((arguments[1] as Number).toLong())
                .atZone(ZoneOffset.UTC)
                .toLocalDate()
        val toDate =
            Instant
                .ofEpochMilli((arguments[2] as Number).toLong())
                .atZone(ZoneOffset.UTC)
                .toLocalDate()

        launchMethod(result) {
            gson.toJson(wrapper.api.get247HrSamples(identifier, fromDate, toDate))
        }
    }

    private fun launchMethod(
        result: Result,
        block: suspend () -> Any?,
    ) {
        scope.launch {
            try {
                val value = block()
                result.success(if (value is Unit) null else value)
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                result.error(e.toString(), e.message, null)
            }
        }
    }
}

class PolarWrapper(
    context: Context,
    val api: PolarBleApi =
        PolarBleApiDefaultImpl.defaultImplementation(
            context,
            PolarBleSdkFeature.entries.toSet() -
                PolarBleSdkFeature.FEATURE_COMPANION_DEVICE_MANAGEMENT,
        ),
    private val sinks: MutableMap<Int, EventSink> = mutableMapOf(),
) : PolarBleApiCallback() {
    init {
        api.setApiCallback(this)
    }

    fun addSink(
        id: Int,
        sink: EventSink,
    ) {
        sinks[id] = sink
    }

    fun removeSink(id: Int) {
        sinks.remove(id)
    }

    private fun success(
        event: String,
        data: Any?,
    ) {
        runOnUiThread { sinks.values.forEach { it.success(mapOf("event" to event, "data" to data)) } }
    }

    fun shutDown() {
        // Do not shutdown the api if other engines are still using it
        if (sinks.isNotEmpty()) return
        try {
            api.shutDown()
        } catch (e: Exception) {
            // This will throw if the API is already shut down
        }
    }

    override fun blePowerStateChanged(powered: Boolean) {
        success("blePowerStateChanged", powered)
    }

    override fun bleSdkFeatureReady(
        identifier: String,
        feature: PolarBleSdkFeature,
    ) {
        success("sdkFeatureReady", listOf(identifier, feature.name))
    }

    override fun bleSdkFeaturesReadiness(
        identifier: String,
        ready: List<PolarBleSdkFeature>,
        unavailable: List<PolarBleSdkFeature>,
    ) {
        success(
            "sdkFeaturesReadiness",
            listOf(
                identifier,
                ready.map { it.name },
                unavailable.map { it.name },
            ),
        )
    }

    override fun deviceConnected(polarDeviceInfo: PolarDeviceInfo) {
        success("deviceConnected", gson.toJson(polarDeviceInfo))
    }

    override fun deviceConnecting(polarDeviceInfo: PolarDeviceInfo) {
        success("deviceConnecting", gson.toJson(polarDeviceInfo))
    }

    override fun deviceDisconnected(
        polarDeviceInfo: PolarDeviceInfo,
        info: PolarBleDisconnectInfo,
    ) {
        success(
            "deviceDisconnected",
            listOf(gson.toJson(polarDeviceInfo), gson.toJson(info)),
        )
    }

    override fun disInformationReceived(
        identifier: String,
        uuid: UUID,
        value: String,
    ) {
        success("disInformationReceived", listOf(identifier, uuid.toString(), value))
    }

    override fun disInformationReceived(
        identifier: String,
        disInfo: DisInfo,
    ) {
        success("disInformationReceived", listOf(identifier, disInfo.key, disInfo.value))
    }

    override fun batteryLevelReceived(
        identifier: String,
        level: Int,
    ) {
        success("batteryLevelReceived", listOf(identifier, level))
    }

    override fun batteryChargingStatusReceived(
        identifier: String,
        chargingStatus: ChargeState,
    ) {
        success("batteryChargingStatusReceived", listOf(identifier, chargingStatus.name))
    }

    override fun htsNotificationReceived(
        identifier: String,
        data: PolarHealthThermometerData,
    ) {
        // Do nothing
    }
}

class StreamingChannel(
    messenger: BinaryMessenger,
    name: String,
    private val api: PolarBleApi,
    private val identifier: String,
    private val feature: PolarDeviceDataType,
    private val scope: CoroutineScope,
    private val channel: EventChannel = EventChannel(messenger, name),
) : EventChannel.StreamHandler {
    private var job: Job? = null

    init {
        channel.setStreamHandler(this)
    }

    override fun onListen(
        arguments: Any?,
        events: EventSink,
    ) {
        // Will be null for some features
        val settings = gson.fromJson(arguments as String, PolarSensorSetting::class.java)

        val stream =
            when (feature) {
                PolarDeviceDataType.HR -> {
                    api.startHrStreaming(identifier)
                }

                PolarDeviceDataType.ECG -> {
                    api.startEcgStreaming(identifier, settings)
                }

                PolarDeviceDataType.ACC -> {
                    api.startAccStreaming(identifier, settings)
                }

                PolarDeviceDataType.PPG -> {
                    api.startPpgStreaming(identifier, settings)
                }

                PolarDeviceDataType.PPI -> {
                    api.startPpiStreaming(identifier)
                }

                PolarDeviceDataType.GYRO -> {
                    api.startGyroStreaming(identifier, settings)
                }

                PolarDeviceDataType.MAGNETOMETER -> {
                    api.startMagnetometerStreaming(
                        identifier,
                        settings,
                    )
                }

                PolarDeviceDataType.TEMPERATURE -> {
                    api.startTemperatureStreaming(
                        identifier,
                        settings,
                    )
                }

                PolarDeviceDataType.PRESSURE -> {
                    api.startPressureStreaming(identifier, settings)
                }

                PolarDeviceDataType.SKIN_TEMPERATURE -> {
                    api.startSkinTemperatureStreaming(identifier, settings)
                }

                PolarDeviceDataType.LOCATION -> {
                    api.startLocationStreaming(identifier, settings)
                }

                PolarDeviceDataType.DERIVED_MEASUREMENT -> {
                    events.error(
                        "UnsupportedOperationException",
                        "Derived measurement streaming is not supported",
                        null,
                    )
                    return
                }
            }

        job?.cancel()
        job = scope.collectToSink(stream, events)
    }

    override fun onCancel(arguments: Any?) {
        job?.cancel()
        job = null
    }

    fun dispose() {
        job?.cancel()
        channel.setStreamHandler(null)
    }
}
