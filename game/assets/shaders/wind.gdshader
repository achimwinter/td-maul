shader_type canvas_item;
// Wind auf Gras/Blumen: Deko-Streifen mit 1 Zeile, UV.y = 0 oben. Wurzel (unten) bleibt fest.
// GL-Compatibility-tauglich (nur Vertex-Versatz).

uniform float strength = 1.8;
uniform float speed = 1.5;

void vertex() {
	float w = 1.0 - UV.y;
	w = w * w;
	float ph = floor(VERTEX.x / 32.0) * 0.9 + floor(VERTEX.y / 32.0) * 0.5;
	VERTEX.x += (sin(TIME * speed + ph) + 0.45 * sin(TIME * speed * 2.7 + ph * 1.7)) * strength * w;
}
