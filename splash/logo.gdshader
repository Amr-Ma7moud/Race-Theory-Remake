shader_type canvas_item;
render_mode unshaded;
uniform int mode = 0;
uniform float phase = 0.0;

void fragment(){
    vec2 p = UV * vec2(480.0,240.0) + vec2(13.0,59.0);
    if (p.y > 245.0) {
        if (mode == 1) {
            COLOR.a *= smoothstep(0.62,0.98,phase);
        }
    } else if (mode != 0) {
        // Unfold both hairpins into a distance along the racing line.
        bool left = p.x < min(283.0, 264.0 + 0.73 * (p.y - 84.0)) && (p.y < 169.0 || p.x < 102.0);
        float turn = left ? 235.0 : 443.0;
        float middle = left ? 123.0 : 117.75;
        float start = left ? 36.0 : 104.0;
        float end_x = left ? 83.0 : 266.0;
        float radius = left ? 26.0 : 18.0;
        float d = p.x - start;
        if (p.x > turn) {
            d = turn - start + radius * (1.570796 - atan(p.y-middle,p.x-turn));
        } else if (p.y < middle) {
            d = turn - start + 3.141593 * radius + turn - p.x;
        }
        float u = clamp(d / (2.0*turn-start-end_x+3.141593*radius),0.0,1.0);
        if (mode == 1) {
            float front = smoothstep(0.0,0.9,phase)*1.06;
            COLOR.a *= smoothstep(0.0,0.055,front-u);
        } else {
            float delta = fract(phase + (left ? 0.0 : 0.5))*1.36 - 0.18 - u;
            float light = (1.0-smoothstep(0.0,0.15,abs(delta))) * (1.0-smoothstep(0.0,0.04,-delta));
            COLOR.rgb = mix(COLOR.rgb, vec3(1.0,0.91,0.66),light);
        }
    }
}
