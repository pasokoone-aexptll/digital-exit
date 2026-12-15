package sh.dreamcloud.exit

import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import org.maplibre.android.MapLibre
import org.maplibre.android.maps.MapView
import org.maplibre.android.maps.Style
import org.maplibre.android.camera.CameraUpdateFactory
import org.maplibre.android.geometry.LatLng
import org.maplibre.android.geometry.LatLngBounds
import org.maplibre.android.style.sources.GeoJsonSource
import org.maplibre.android.style.layers.CircleLayer
import org.maplibre.android.style.layers.FillLayer
import org.maplibre.android.style.layers.PropertyFactory
import org.maplibre.android.style.expressions.Expression
import org.json.JSONObject
import sh.dreamcloud.exit.core.MapFeatures
import java.time.Instant

@Composable fun MapSurface(street: JSONObject? = null, presence: JSONObject? = null, pins: JSONObject? = null,
    focus: android.location.Location? = null, onCenter: ((LatLng) -> Unit)? = null, onPin: ((JSONObject) -> Unit)? = null) {
    val context = LocalContext.current
    val owner = LocalLifecycleOwner.current
    var fittedArea by remember { mutableStateOf<String?>(null) }
    val center = androidx.compose.runtime.rememberUpdatedState(onCenter)
    val select = androidx.compose.runtime.rememberUpdatedState(onPin)
    val rows = androidx.compose.runtime.rememberUpdatedState(pins)
    val mapView = remember {
        MapLibre.getInstance(context)
        MapView(context).apply {
            onCreate(null)
            getMapAsync { map ->
                map.addOnCameraIdleListener { map.cameraPosition.target?.let { center.value?.invoke(it) } }
                map.addOnMapClickListener { position ->
                    val point = map.projection.toScreenLocation(position)
                    val records = rows.value?.optJSONArray("pins") ?: return@addOnMapClickListener false
                    for (index in 0 until records.length()) {
                        val pin = records.getJSONObject(index)
                        val place = pin.optJSONObject("place") ?: continue
                        val pos = map.projection.toScreenLocation(LatLng(place.getDouble("lat"),place.getDouble("lon")))
                        if (kotlin.math.hypot(point.x-pos.x,point.y-pos.y) < 24 * resources.displayMetrics.density) {
                            select.value?.invoke(pin)
                            return@addOnMapClickListener true
                        }
                    }
                    false
                }
                val source = BuildConfig.MAP_STYLE_URL
                if (source.isNotBlank()) map.setStyle(source)
                else map.setStyle(Style.Builder().fromJson("{\"version\":8,\"sources\":{},\"layers\":[{\"id\":\"background\",\"type\":\"background\",\"paint\":{\"background-color\":\"#ffffff\"}}]}"))
            }
        }
    }
    androidx.compose.runtime.LaunchedEffect(focus) {
        if (focus != null) mapView.getMapAsync { map ->
            map.animateCamera(CameraUpdateFactory.newLatLngZoom(LatLng(focus.latitude,focus.longitude),16.0))
        }
    }
    DisposableEffect(owner, mapView) {
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_START -> mapView.onStart()
                Lifecycle.Event.ON_RESUME -> mapView.onResume()
                Lifecycle.Event.ON_PAUSE -> mapView.onPause()
                Lifecycle.Event.ON_STOP -> mapView.onStop()
                Lifecycle.Event.ON_DESTROY -> mapView.onDestroy()
                else -> Unit
            }
        }
        owner.lifecycle.addObserver(observer)
        onDispose { owner.lifecycle.removeObserver(observer); mapView.onPause(); mapView.onStop(); mapView.onDestroy() }
    }
    AndroidView(factory = { mapView }, modifier = Modifier.fillMaxSize().testTag("map.map"), update = { view ->
        view.getMapAsync { map -> map.getStyle { style ->
            fun source(id: String, geojson: String) {
                val old = style.getSourceAs<GeoJsonSource>(id)
                if (old == null) style.addSource(GeoJsonSource(id, geojson)) else old.setGeoJson(geojson)
            }
            source("street-area", MapFeatures.area(street))
            source("street-stickers", MapFeatures.stickers(street))
            source("street-presence", MapFeatures.presence(presence, Instant.now()))
            source("street-pins", MapFeatures.pins(pins))
            if (style.getLayer("street-area-fill") == null) style.addLayer(FillLayer("street-area-fill", "street-area")
                .withProperties(PropertyFactory.fillColor("#4c9b7f"), PropertyFactory.fillOpacity(0.16f), PropertyFactory.fillOutlineColor("#25795c")))
            if (style.getLayer("street-sticker-dots") == null) style.addLayer(CircleLayer("street-sticker-dots", "street-stickers")
                .withProperties(PropertyFactory.circleColor("#666666"), PropertyFactory.circleRadius(5f)))
            if (style.getLayer("street-presence-dots") == null) style.addLayer(CircleLayer("street-presence-dots", "street-presence")
                .withProperties(PropertyFactory.circleColor("#4c9b7f"), PropertyFactory.circleRadius(Expression.get("radius")),
                    PropertyFactory.circleOpacity(Expression.get("opacity"))))
            if (style.getLayer("street-pin-dots") == null) style.addLayer(CircleLayer("street-pin-dots", "street-pins")
                .withProperties(PropertyFactory.circleColor("#285dff"), PropertyFactory.circleRadius(10f)))
            val area = street?.optJSONArray("area")
            val revision = street?.optString("id") + ":" + street?.optInt("area_version")
            if (area != null && area.length() >= 3 && fittedArea != revision) {
                fittedArea = revision
                val bounds = LatLngBounds.Builder()
                for (index in 0 until area.length()) {
                    val coordinate = area.getJSONObject(index)
                    bounds.include(LatLng(coordinate.getDouble("lat"), coordinate.getDouble("lon")))
                }
                view.post { map.animateCamera(CameraUpdateFactory.newLatLngBounds(bounds.build(), 48)) }
            }
        } }
    })
}
