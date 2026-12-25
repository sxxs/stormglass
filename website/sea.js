// The sea in the first and the last section, drawn by the graphics chip.
// It runs only while it is on screen, at up to 24 frames a second; see also the pause button.
const VERTEX = 'attribute vec2 a;void main(){gl_Position=vec4(a,0.,1.);}';
const FRAGMENT = `
precision highp float;
uniform vec2 size; uniform float time, storm, lamp, dawn; uniform vec2 lampAt; uniform vec3 view;

const vec3 PAPER = vec3(.925, .895, .800), INK = vec3(.050, .105, .190), PRUSSIAN = vec3(.075, .190, .345), BLUE = vec3(.165, .365, .530), PALE = vec3(.560, .715, .745);

float hash(vec2 p) { p = fract(p * vec2(127.31, 311.73)); p += dot(p, p + 34.17); return fract(p.x * p.y); }
vec2 hash2(vec2 p) { return vec2(hash(p), hash(p + 41.7)); }
float noise(vec2 p) {
  vec2 i = floor(p), f = fract(p); f = f * f * (3. - 2. * f);
  return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + 1.), f.x), f.y);
}
float cloud(vec2 p) { float s = 0., a = .5; for (int i = 0; i < 4; i++) { s += a * noise(p); p = p * 2.03 + 17.; a *= .5; } return s; }
float px; // one pixel
float edge(float d) { return smoothstep(-px, px, d); }

// Signed distance to an ellipse, near enough for drawing; negative inside.
float oval(vec2 p, vec2 r) { float a = length(p / r), b = length(p / (r * r)); return a * (a - 1.) / max(b, .001); }
// Pointed fingers along an outline that bend over with their length, as foam does in the old prints.
float claws(float along, float d, float count, float bend) {
  float x = along * count + bend * d * count, i = floor(x), f = fract(x);
  float tip = .30 + .4 * hash(vec2(i, 3.)), rise = f < tip ? f / tip : (1. - f) / (1. - tip);
  return pow(rise, 1.35) * (.45 + .55 * hash(vec2(i, 9.)));
}
float rolling(float x, float seed, float len) {
  x = x / len + seed; float k = noise(vec2(x * .37, seed)) * .5 + .6, w = abs(sin(x * 3.14159));
  return (1. - pow(w, .62)) * k;
}

// Prints one wave over what is there. depth > 0 is water, along runs with its outline, rough is where it breaks.
vec3 print(vec3 under, vec2 p, float depth, float along, float rough, float scale, vec3 deep, vec3 light) {
  vec2 q = p / scale; float e = depth / scale, w = px / scale;
  float big = claws(along / scale - time * .016, e, 6.5, .95), small = claws(along / scale - time * .022, e, 17., .62), tiny = claws(along / scale - time * .016, e, 39., .5);
  float d = e + rough * (big * .105 + small * .044 + tiny * .012 - .035);
  float inside = smoothstep(-w, w, d);
  // Bands that follow the back of the wave, cut with a wavering knife.
  float band = e * 10. + (cloud(q * vec2(1.7, 1.2) + 5.) - .5) * 1.5, f = abs(fract(band) - .5), s = w * 10.;
  vec3 body = mix(deep, light, smoothstep(.25 - s, .25 + s, f) * smoothstep(9., 1., band));
  body = mix(body, PALE, smoothstep(.42 - s, .42 + s, f) * smoothstep(6., 1., band) * .85);
  // Foam runs back into the blue in fingers of its own.
  float reach = .010 + rough * (.035 + .125 * claws(along / scale + .37 - time * .016, -e, 8.5, .55) + .06 * claws(along / scale + .11 - time * .016, -e, 23., .3) + .04 * cloud(q * 4.));
  float foamy = smoothstep(-w, w, reach - e);
  float fold = claws(along / scale + .2 - time * .016, e, 13., .7) * .075 + .018;
  vec3 foam = mix(PAPER, PALE, smoothstep(-w, w, e - fold) * smoothstep(-w, w, fold + .035 * big - e + .012) * rough);
  foam = mix(foam, BLUE, (1. - smoothstep(.0012, .0012 + w * 1.6, abs(e - fold))) * rough * .8);
  body = mix(body, foam, foamy);
  // The key block: dark outlines.
  float line = .0020 + .0012 * noise(q * 9.);
  body = mix(body, INK, 1. - smoothstep(line, line + w * 1.5, abs(d - line)));
  body = mix(body, INK, (1. - smoothstep(line * .5, line * .5 + w * 1.5, abs(reach - e))) * .7);
  vec3 all = mix(under, body, inside);
  // Drops that have left the crest.
  vec2 g = q * 24. + vec2(-time * .35, time * .18); float drop = hash(floor(g)), near = smoothstep(-.20, -.02, e) * smoothstep(.35, .8, rough);
  float spot = length(fract(g) - .3 - .4 * hash2(floor(g) + 7.)) - (.07 + .16 * fract(drop * 9.));
  return mix(all, PAPER, (1. - inside) * step(1. - near * .5, drop) * (1. - smoothstep(-w * 24., w * 24., spot)));
}

// Height of the wave rows behind the great one.
float row(float k, float x, float t) {
  return -.30 - k * .17 + .035 * sin(t * (.62 - k * .06) + k * 2.) + (.17 + k * .07) * rolling(x - t * (.034 + k * .026), k * 2.3 + .4, .62 + k * .30);
}
// A long, narrow rowing boat, cut like the waves: paper, two blues and the dark line. p is in boat lengths.
float stroke(float d, float wide_, float w) { return 1. - smoothstep(wide_, wide_ + w * 1.4, abs(d)); }
vec3 boat(vec3 under, vec2 p, float lit, float w) {
  float n = noise(p * vec2(30., 60.)) - .5, x = p.x, line = .0065 + .005 * n;
  // The sheer: almost flat amidships, a long prow on the right, a short stern on the left.
  float sheer = .035 + .20 * pow(max(x, 0.), 2.2) * 2.2 + .14 * pow(max(-x, 0.), 2.) * 1.6;
  float keel = -.075 + .62 * pow(max(x + .05, 0.), 2.6) * 1.9 + 1.3 * pow(max(-x - .12, 0.), 2.);
  float hull = min(min(sheer - p.y, p.y - keel) * .92, .53 - abs(x + .01));
  vec3 c = under;
  // The crew, bent low, in a row.
  for (int i = 0; i < 4; i++) {
    float k = float(i); vec2 b = p - vec2(-.24 + k * .125, .050 + .006 * hash(vec2(k, 2.)));
    b.x += b.y * .45;
    float coat = oval(b, vec2(.055, .078)), head = oval(b - vec2(.022, .092), vec2(.029, .031));
    c = mix(c, mod(k, 2.) < .5 ? PRUSSIAN : BLUE, smoothstep(w, -w, coat)); c = mix(c, INK, stroke(coat, line * .7, w));
    c = mix(c, PAPER * 1.08, smoothstep(w, -w, head)); c = mix(c, INK, stroke(head, line * .6, w));
  }
  // The lantern hangs from a thin pole at the stern.
  float pole = max(abs(x + .40 - .05 * p.y) - .003, max(.05 - p.y, p.y - .27)), lamp_ = oval(p - vec2(-.375, .215), vec2(.024, .034));
  c = mix(c, INK, 1. - smoothstep(0., w * 1.4, pole));
  c = mix(c, vec3(.95, .66, .34), lit * .75 * exp(-dot(p - vec2(-.375, .215), p - vec2(-.375, .215)) * 90.));
  c = mix(c, mix(PALE, vec3(1., .74, .42), lit), smoothstep(w, -w, lamp_)); c = mix(c, INK, stroke(lamp_, line * .6, w));
  // Hull: pale wood, a shaded bottom, planks.
  vec3 wood = mix(PAPER * vec3(1.06, 1.0, .90), PALE * .95, smoothstep(-w, w, mix(sheer, keel, .55) - p.y + n * .012));
  wood = mix(wood, INK, stroke(p.y - mix(sheer, keel, .24), line * .35, w) * .8);
  wood = mix(wood, INK, stroke(p.y - mix(sheer, keel, .55), line * .3, w) * .6);
  c = mix(c, wood, smoothstep(-w, w, hull));
  return mix(c, INK, stroke(hull, line, w));
}
vec2 aboard(vec2 uv, float x, float h, float slope, float len) { vec2 p = uv - vec2(x, h + .075 * len); float a = atan(slope) * .8, c = cos(a), s = sin(a); return vec2(c * p.x + s * p.y, c * p.y - s * p.x) / len; }

void main() {
  vec2 frag = gl_FragCoord.xy, uv = (frag * 2. - size) / size.y;
  px = 2. / size.y;
  float wide = size.x / size.y;
  vec2 aim = uv - lampAt;
  // The light spreads in steps, like a colour wiped from the block.
  float glow = exp(-dot(aim, aim) * 1.05) * lamp;
  float steps = glow * 6. + (noise(frag * .7) - .5) * .5; glow = mix(glow, floor(steps + .5) / 6., .55);

  // On a narrow page the scene is smaller and sits above the panel.
  uv = (uv - view.xy) * view.z; px *= view.z; wide *= view.z;

  // Sky, wiped from dark to light, with the grain of the block.
  float grain = noise(vec2(uv.x * 2.2 + cloud(uv * 1.3) * 2., uv.y * 46.)) - .5; grain *= mix(1., .45, dawn);
  vec3 sky = mix(vec3(.47, .56, .57), vec3(.105, .175, .265), smoothstep(-.25, .95, uv.y + grain * .10));
  float bank = cloud(vec2(uv.x * .9 - time * .012, uv.y * 3.4));
  sky = mix(sky, sky * .72, edge(bank - .56 - .1 * sin(uv.x * 2.)) * .6 * storm);
  sky = mix(sky, vec3(.68, .585, .45), clamp(glow, 0., 1.) * .70);
  vec3 morning = mix(vec3(.955, .690, .455), vec3(.640, .800, .815), smoothstep(-.32, .55, uv.y + grain * .07));
  morning = mix(morning, vec3(.330, .520, .625), smoothstep(.78, 1.22, uv.y + grain * .12));
  morning = mix(morning, PRUSSIAN, smoothstep(1.10, 1.55, uv.y + grain * .12));
  morning = mix(morning, vec3(.027, .071, .133), smoothstep(1.42, 1.86, uv.y + grain * .10));
  sky = mix(sky, morning, min(dawn, 1.));
  if (dawn > .5) sky = mix(sky, vec3(.985, .865, .640), edge(min(.19, wide * .34) - length(uv - vec2(wide * .36, -.30))));
  vec3 colour = sky + grain * .035;

  float t = time;
  if (dawn > 1.5) {
    // From the fog down into the water: rows that grow darker and end in the colour of the next section.
    colour = vec3(.725, .784, .788);
    for (int i = 0; i < 5; i++) {
      float k = float(i), len = .95 + k * .32, x = uv.x + k * 1.9 - t * (.05 + .02 * k) * (mod(k, 2.) < .5 ? 1. : -1.), r = rolling(x, k * 1.3, len);
      float h = .42 - k * .36 + .04 * sin(t * .5 + k * 1.7) + (.36 + .04 * k) * r;
      colour = print(colour, vec2(x, uv.y) + k * 4., h - uv.y, x, .06 + .8 * smoothstep(.35, .8, r), .75 + k * .1, mix(vec3(.45, .58, .66), vec3(.075, .212, .341), k / 4.), mix(vec3(.60, .71, .76), vec3(.10, .27, .42), k / 4.));
    }
    colour = mix(vec3(.075, .212, .341), colour, smoothstep(-1., -.72, uv.y));
  } else if (dawn > .5) {
    for (int i = 0; i < 5; i++) {
      float k = float(i), len = .55 + k * .28, base = -.44 - k * .125;
      float h = base + (.030 + k * .012) * rolling(uv.x + t * .02 * (k + 1.), k * 1.7, len) + .008 * sin(uv.x * 3. + k + t * .4);
      if (i == 1) { float bl = min(.24, wide * .5), bx = wide * .36 + .10 + .03 * sin(t * .1); colour = boat(colour, aboard(uv, bx, -.462 + .006 * sin(t * .7), .05 * sin(t * .7 + 1.), bl), 0., px / bl); }
      colour = print(colour, uv + k * 3., h - uv.y, uv.x + t * .02 * (k + 1.), .03, .55 + k * .12, mix(vec3(.36, .52, .56), PRUSSIAN, k / 4.), mix(vec3(.60, .70, .68), BLUE, k / 4.));
    }
  } else {
    vec2 ferry = vec2(9.);
    // Far waves, paler with distance.
    for (int i = 0; i < 3; i++) {
      float k = float(i), sx = uv.x + .10 * uv.y, h = row(k, sx, t), x = uv.x - t * (.034 + k * .026);
      float peak = smoothstep(.32, .8, rolling(sx - t * (.034 + k * .026), k * 2.3 + .4, .62 + k * .30));
      if (i == 1) {
        float bx = min(.26, wide * .62), y0 = row(1., bx - .03, t), a = row(1., bx - .12, t), b = row(1., bx + .06, t);
        colour = boat(colour, aboard(uv, bx, mix(y0, (a + b) * .5, .5), (b - a) / .18, .27), lamp, px / .27); ferry = vec2(bx, y0 + .05);
      }
      vec3 deep = mix(vec3(.26, .38, .45), PRUSSIAN, k / 2.), light = mix(vec3(.40, .53, .58), BLUE, k / 2.);
      colour = print(colour, vec2(x, uv.y) + k * 5., h - uv.y, x, .08 + .80 * peak, .42 + k * .16, deep, light);
    }
    // The great wave rises on the left and reaches for the panel.
    float breath = sin(t * .55), late = sin(t * .55 - 1.1);
    vec2 shift = vec2((view.z > 1. ? -.16 : wide > 1.6 ? (1.6 - wide) * .75 : (max(wide, 1.1) - 1.6) * .6) + .07 * late, .075 * breath), o = uv - shift;
    // The lip bends down and closes a little, as if it reached for something.
    vec2 r = o - vec2(-.02, .20); float bend = (.62 + .20 * late) * exp(-dot(r, r) * 5.5), cb = cos(bend), sb = sin(bend);
    o = vec2(-.02, .20) + vec2(cb * r.x - sb * r.y, sb * r.x + cb * r.y);
    vec2 back = o - vec2(-.86, -.27), hollow = o - vec2(.06, -.30);
    float lean = -.16 - .05 * late; hollow = mat2(cos(lean), sin(lean), -sin(lean), cos(lean)) * hollow;
    float outer = -oval(back, vec2(1.10, 1.02)), inner = oval(hollow, vec2(.57 - .02 * breath, .50));
    float d = min(outer, inner);
    // Rough at the lip: most at the tip, less over the back and down the face.
    float tip = length(o - vec2(.14, .16));
    float rough = outer < inner ? smoothstep(1.35, .25, tip) : smoothstep(.62, .12, tip);
    float along = outer < inner ? atan(back.y, back.x) * 1.05 : 5. + atan(hollow.y, hollow.x) * .54;
    colour = print(colour, o, d, along, .06 + .94 * rough, 1.05, PRUSSIAN, BLUE);
    // The trough in front.
    float x = uv.x - t * .10, h = -.93 + .05 * sin(t * .55 + 1.4) + .30 * rolling(x, 7.7, 1.25);
    colour = print(colour, vec2(x, uv.y) + 9., h - uv.y, x, .08 + .6 * smoothstep(.35, .8, rolling(x, 7.7, 1.25)), .85, INK * 1.35, PRUSSIAN * 1.25);

    // Rain as the printmakers cut it: thin straight lines.
    for (int i = 0; i < 2; i++) {
      float k = float(i), sx = uv.x + uv.y * (.20 + .05 * k), n = 34. + 17. * k, id = floor(sx * n), at_ = fract(sx * n) - .5;
      float run = fract(uv.y * .55 + t * (1.1 + .3 * k) + hash(vec2(id, k)) * 7.);
      colour = mix(colour, mix(vec3(.66, .75, .76), PAPER, glow), (1. - smoothstep(.0, px * n * 1.7, abs(at_))) * step(.45, hash(vec2(id, k + 3.))) * smoothstep(.0, .05, run) * smoothstep(.62, .5, run) * .15 * storm);
    }
    // Night over everything the lamp does not reach.
    vec3 night = colour * vec3(.42, .56, .72) + vec3(.004, .012, .022);
    vec3 warm = colour * vec3(.86, .82, .76);
    // The boat carries a light of its own.
    vec2 near = uv - ferry; float own = lamp * .75 * exp(-dot(near, near) * 34.);
    colour = mix(night, warm, clamp(max(glow * .98, own), 0., 1.));
    // Muted, so that the panel stays the brightest thing in the picture.
    colour = mix(vec3(dot(colour, vec3(.25, .6, .15))), colour, .80);
  }
  // Paper fibres and thin ink.
  colour *= .955 + .09 * noise(frag * vec2(.9, .35)) * noise(frag * .06 + 3.) + .035 * (noise(frag * 1.3) - .5);
  gl_FragColor = vec4(colour, 1.);
}`;

function sea(canvas, { storm, dawn, lampAt = () => [0, 0], view = () => [0, 0, 1], moving }) {
  const gl = canvas.getContext('webgl', { antialias: false, alpha: false, powerPreference: 'low-power' });
  if (!gl) return null;
  const program = gl.createProgram();
  for (const [type, source] of [[gl.VERTEX_SHADER, VERTEX], [gl.FRAGMENT_SHADER, FRAGMENT]]) {
    const shader = gl.createShader(type);
    gl.shaderSource(shader, source);
    gl.compileShader(shader);
    gl.attachShader(program, shader);
  }
  gl.linkProgram(program);
  if (!gl.getProgramParameter(program, gl.LINK_STATUS)) { console.warn(gl.getProgramInfoLog(program)); return null; }
  gl.useProgram(program);
  gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
  gl.enableVertexAttribArray(0);
  gl.bindAttribLocation(program, 0, 'a');
  gl.vertexAttribPointer(gl.getAttribLocation(program, 'a'), 2, gl.FLOAT, false, 0, 0);
  const at = name => gl.getUniformLocation(program, name);
  const u = { size: at('size'), time: at('time'), storm: at('storm'), lamp: at('lamp'), dawn: at('dawn'), lampAt: at('lampAt'), view: at('view') };
  let clock = 40, last = 0, lamp = 1, target = 1, visible = false, playing = moving, frame = 0;

  function draw() {
    const w = canvas.clientWidth, h = canvas.clientHeight, scale = Math.min(devicePixelRatio || 1, 1700 / Math.max(w, h));
    const W = Math.max(1, Math.round(w * scale)), H = Math.max(1, Math.round(h * scale));
    if (canvas.width !== W || canvas.height !== H) { canvas.width = W; canvas.height = H; }
    gl.viewport(0, 0, W, H);
    gl.uniform2f(u.size, W, H);
    gl.uniform1f(u.time, clock); gl.uniform1f(u.storm, storm); gl.uniform1f(u.dawn, dawn); gl.uniform1f(u.lamp, dawn ? 0 : lamp);
    gl.uniform2f(u.lampAt, ...lampAt(w, h));
    gl.uniform3f(u.view, ...view(w, h));
    gl.drawArrays(gl.TRIANGLES, 0, 3);
    canvas.classList.add('drawn');
  }
  function tick(now) {
    frame = 0;
    const active = visible && !document.hidden, fading = Math.abs(target - lamp) > .004;
    if (!active || (!playing && !fading)) { last = 0; return; }
    if (now - last >= 40) {
      const by = last ? Math.min((now - last) / 1000, .1) : .033;
      last = now;
      if (playing) clock += by;
      lamp += (target - lamp) * Math.min(1, by * (target ? 14 : 7));
      if (Math.abs(target - lamp) <= .004) lamp = target;
      draw();
    }
    frame = requestAnimationFrame(tick);
  }
  const wake = () => { if (!frame) frame = requestAnimationFrame(tick); };
  new IntersectionObserver(([e]) => { visible = e.isIntersecting; if (visible) { draw(); wake(); } }, { rootMargin: '120px' }).observe(canvas);
  new ResizeObserver(() => { if (visible) draw(); }).observe(canvas);
  document.addEventListener('visibilitychange', wake);
  return {
    light(on, now) { target = on ? 1 : 0; if (now) { lamp = target; if (visible) draw(); } else wake(); },
    play(on) { playing = on; wake(); },
  };
}
