// =====================================================================
//  Jasper v1 enclosure — nightstand wedge
//  Pi Zero 2 W + MAX98357A + 2x INMP441 + 40 mm speaker + 6x 24 mm
//  arcade buttons + 5 mm RGB LED.  PLA on an Anycubic Kobra Max.
//
//  Parts (export each with -D 'part="..."'):
//    body      shell, print upright (open top up), no supports
//    top       button plate, already flipped face-down for printing
//    fit_test  small coupon: button / LED / screw fit before the big print
//    assembly  preview only
//
//  Plan coordinates: x = width (left->right as the user faces it),
//  y = depth (0 = front, speaker side), z = up.
// =====================================================================

part = "assembly";

/* ------------------------- MEASURE / ADJUST ------------------------- */
btn_hole     = 24.0;   // 24 mm arcade button panel hole (print fit_test first)
btn_nut_d    = 30.0;   // clearance for the button's nut / snap body
btn_depth    = 34.0;   // body + microswitch depth below the panel
spk_d        = 40.0;   // speaker frame (rim) outer diameter: MEASURE with calipers
spk_flange   = 3.0;    // speaker rim/flange thickness (slot depth)
spk_depth    = 18.0;   // front of rim to back of magnet (clearance check + preview only)
spk_grille_r = 0.4 * spk_d;   // grille hole field radius (cone area)
spk_hole_d   = 3.2;    // grille diamond, tip to tip (same open area as a 2.6 mm round hole)
led_d        = 5.1;    // 5 mm LED (teardrop in the front wall so its top self-supports)
screw_pilot  = 2.5;    // M3 self-tapping into PLA (use 4.0 for M3 heat-set inserts)
pi_pilot     = 2.2;    // M2.5 self-tapping into PLA standoffs
pi_off       = [2.0, 2.0]; // Pi shift [x: right, away from the back-left lid post;
                           //           y: forward, away from the back wall]. The micro-USB/HDMI
                           // connectors overhang the board edge, so 0 jams them into the wall.
pwr_open     = [13, 9];    // power-cable opening (w, h); room for the plug's overmold

/* ------------------------------ shape ------------------------------- */
W  = 130;     // width
D  = 110;     // depth
Hf = 55;      // height at the front edge
Hb = 77;      // height at the back edge
wall  = 2.4;
floor_t = 2.4;
r_corner = 6;
plate_t  = 3.0;
lip_d    = 1.8;     // plate locating lip depth
lip_w    = 1.6;
lip_clear= 0.5;

A    = atan((Hb - Hf) / D);   // slope angle
cosA = cos(A);
function ztop(y) = Hf + (Hb - Hf) * y / D;

/* ---------------------------- layout -------------------------------- */
// buttons: front row (closest to user) and back row
btn_x  = [W/2 - 34, W/2, W/2 + 34];
row_f  = 44;
row_b  = 78;
// icons per button: front row ⏸ ▶ ⏭ ; back row 🔉 ⟲ 🔊
buttons = [
  [btn_x[0], row_f, "pause"], [btn_x[1], row_f, "play"],    [btn_x[2], row_f, "next"],
  [btn_x[0], row_b, "voldn"], [btn_x[1], row_b, "restart"], [btn_x[2], row_b, "volup"],
];
mics    = [[W/2 - 17, 95], [W/2 + 17, 95]];   // INMP441 pockets under the plate
mic_pocket_d = 15.5;
mic_hole_d   = 2.0;
posts   = [[wall+3.5, wall+3.5], [W-wall-3.5, wall+3.5], [wall+3.5, D-wall-3.5], [W-wall-3.5, D-wall-3.5]];
post_d  = 8;

spk_c   = [W/2, 28];          // speaker centre (x, z) on the front wall
led_pos = [W - 18, 28];       // LED (x, z) on the front wall

// Pi Zero 2 W: rotated 180 deg so its port edge faces the back wall
pi_x0     = 12 + pi_off[0];              // x of the board's right end after rotation
pi_yback  = D - wall - 1.0 - pi_off[1];  // y of the port edge
pi_stand  = 4.0;
pi_pcb    = 1.4;
function pi_pt(lx, ly) = [pi_x0 + 65 - lx, pi_yback - ly];
pi_holes  = [[3.5,3.5],[61.5,3.5],[3.5,26.5],[61.5,26.5]];
pwr_lx    = 54.0;             // PWR micro-USB centre along the board (from SD end)

amp_box   = [98, 24, 22, 21]; // x, y, w, d inner cradle for the MAX98357A breakout

$fn = 64;

/* ---------------------------- helpers ------------------------------- */
// Holes through the vertical front wall are printed lying on their side, so their tops are
// overhangs. Shapes whose upper edges are at 45 deg print open with no supports or drilling.
// 2D shapes for use under rotate([-90, 0, 0]), which maps 2D -y to world +z (up).
module diamond2d(d) { rotate(45) square(d / sqrt(2), center = true); }
module teardrop2d(d) { hull() { circle(d = d); translate([0, -d / 2 * sqrt(2)]) circle(d = 0.01); } }
module wall_hole(x, z, h) {
  translate([x, -1, z]) rotate([-90, 0, 0]) linear_extrude(height = h) children();
}

module rrect(x0, y0, x1, y1, r) {
  translate([x0 + r, y0 + r]) offset(r = r) square([x1 - x0 - 2*r, y1 - y0 - 2*r]);
}
module footprint(inset = 0) { rrect(inset, inset, W - inset, D - inset, max(r_corner - inset, 0.5)); }

// side profile wedge, extruded across the full width
module wedge(zlift = 0, inset = 0, base = 0) {
  rotate([90, 0, 90]) linear_extrude(W)
    polygon([[inset, base], [D - inset, base], [D - inset, Hb + zlift], [inset, Hf + zlift]]);
}

// place children in the plate frame at plan point (x, y): z = plate surface normal
module on_plate(x, y, t = 0) {
  translate([x, y, ztop(y)]) rotate([A, 0, 0]) translate([0, 0, t]) children();
}

/* ------------------------------ icons ------------------------------- */
module icon2d(k) {
  s = 1.0;
  if (k == "play")    polygon([[-2.2,-2.6],[-2.2,2.6],[2.6,0]]);
  if (k == "pause")   { translate([-2.4,-2.6]) square([1.6,5.2]); translate([0.8,-2.6]) square([1.6,5.2]); }
  if (k == "next")    { polygon([[-2.8,-2.6],[-2.8,2.6],[1.2,0]]); translate([1.6,-2.6]) square([1.2,5.2]); }
  if (k == "restart") difference() { circle(r = 3.0); circle(r = 1.8); translate([0, -0.2]) square([4, 4]); }
  if (k == "voldn")   { polygon([[-3,-1],[-3,1],[-1.6,1],[0.4,2.6],[0.4,-2.6],[-1.6,-1]]); translate([1.4,-0.5]) square([2.2,1.0]); }
  if (k == "volup")   { polygon([[-3,-1],[-3,1],[-1.6,1],[0.4,2.6],[0.4,-2.6],[-1.6,-1]]);
                        translate([1.4,-0.5]) square([2.2,1.0]); translate([2.0,-1.1]) square([1.0,2.2]); }
  if (k == "restart") polygon([[0.4, 1.6],[3.6, 1.2],[1.2, 4.0]]);   // arrow head
}

/* =============================== BODY ============================== */
module body() {
  difference() {
    union() {
      difference() {
        intersection() { wedge(); linear_extrude(Hb + 1) footprint(); }
        // hollow: open at the top
        translate([0, 0, floor_t]) intersection() {
          wedge(zlift = 20);
          linear_extrude(Hb + 30) footprint(wall);
        }
      }
      // lid screw posts, fused to the corners, trimmed to the slope
      intersection() {
        wedge();
        for (p = posts) translate([p[0], p[1], 0]) cylinder(d = post_d, h = Hb);
      }
      // Pi standoffs
      for (h = pi_holes) let(p = pi_pt(h[0], h[1]))
        translate([p[0], p[1], 0]) cylinder(d = 5.5, h = floor_t + pi_stand);
      // speaker: retaining ribs behind the flange + support ledge
      for (sx = [-1, 1]) translate([spk_c[0] + sx * (spk_d/2 - 0.25) - 1.75, wall + spk_flange + 0.3, 0])
        cube([3.5, 2.0, spk_c[1] + spk_d/2 - 6]);
      translate([spk_c[0] - 10, wall, 0]) cube([20, spk_flange + 2.3, spk_c[1] - spk_d/2]);
      // side guides so the speaker drops in centred
      for (sx = [-1, 1]) translate([spk_c[0] + sx * (spk_d/2 + 0.4) + (sx < 0 ? -2 : 0), wall, 0])
        cube([2, spk_flange + 2.3, spk_c[1] + 6]);
      // amp cradle
      translate([amp_box[0] - 1.6, amp_box[1] - 1.6, 0])
        difference() {
          cube([amp_box[2] + 3.2, amp_box[3] + 3.2, floor_t + 4]);
          translate([1.6, 1.6, floor_t]) cube([amp_box[2], amp_box[3], 10]);
          translate([1.6 + amp_box[2]/2 - 4, -1, floor_t + 1]) cube([8, 5, 10]);   // wire notch
        }
    }
    // lid screw pilots, drilled along the plate normal
    for (p = posts) on_plate(p[0], p[1], -14) cylinder(d = screw_pilot, h = 15);
    // Pi standoff pilots
    for (h = pi_holes) let(p = pi_pt(h[0], h[1]))
      translate([p[0], p[1], floor_t + pi_stand - 5.5]) cylinder(d = pi_pilot, h = 6);
    // speaker grille (hex field of self-supporting diamond holes)
    for (i = [-6:6], j = [-6:6]) let(gx = i * 4.2 + (j % 2) * 2.1, gz = j * 3.64)
      if (sqrt(gx*gx + gz*gz) <= spk_grille_r)
        wall_hole(spk_c[0] + gx, spk_c[1] + gz, wall + 2) diamond2d(spk_hole_d);
    // status LED (teardrop, point up)
    wall_hole(led_pos[0], led_pos[1], wall + 2) teardrop2d(led_d);
    // micro-USB power through the back wall
    let(p = pi_pt(pwr_lx, 0))
      translate([p[0] - pwr_open[0] / 2, D - wall - 1, floor_t + pi_stand + pi_pcb + 1.3 - pwr_open[1] / 2])
        cube([pwr_open[0], wall + 2, pwr_open[1]]);
    // back vents
    for (i = [0:5]) translate([52 + i * 9, D - wall - 1, 30]) cube([3, wall + 2, 22]);
    // floor vents under the Pi
    for (i = [0:5]) translate([24 + i * 8, D - 30, -1]) cube([2.4, 18, floor_t + 2]);
    // rubber-foot recesses
    for (fx = [14, W - 14], fy = [14, D - 26]) translate([fx, fy, -0.01]) cylinder(d = 10.4, h = 0.8);
  }
}

/* ============================ TOP PLATE ============================= */
module top_plate_world() {
  difference() {
    union() {
      // plate: footprint in plan, mapped into the plate frame
      translate([0, 0, Hf]) rotate([A, 0, 0])
        linear_extrude(plate_t) scale([1, 1/cosA]) footprint();
      // locating lip hanging inside the walls
      translate([0, 0, Hf]) rotate([A, 0, 0]) translate([0, 0, -lip_d])
        linear_extrude(lip_d + 0.01) difference() {
          scale([1, 1/cosA]) footprint(wall + lip_clear);
          scale([1, 1/cosA]) footprint(wall + lip_clear + lip_w);
          for (p = posts) translate([p[0], p[1] / cosA]) circle(d = post_d + 1.2);
        }
    }
    // buttons
    for (b = buttons) on_plate(b[0], b[1], -5) cylinder(d = btn_hole, h = plate_t + 10);
    // icons: front row in front of the button, back row behind it
    for (b = buttons) let(dy = (b[1] == row_f) ? -(btn_hole/2 + 6) : (btn_hole/2 + 5.5))
      on_plate(b[0], b[1] + dy, plate_t - 0.6) linear_extrude(1) icon2d(b[2]);
    // mics: pocket from below + sound hole
    for (m = mics) {
      on_plate(m[0], m[1], -0.01) cylinder(d = mic_pocket_d, h = 1.2);
      on_plate(m[0], m[1], -1) cylinder(d = mic_hole_d, h = plate_t + 2, $fn = 24);
    }
    // lid screws: clearance + 90 deg countersink on top
    for (p = posts) {
      on_plate(p[0], p[1], -3) cylinder(d = 3.4, h = plate_t + 6);
      on_plate(p[0], p[1], plate_t - 1.8) cylinder(d1 = 3.0, d2 = 6.8, h = 1.82);
    }
    // name
    on_plate(W/2, 13, plate_t - 0.6) linear_extrude(1)
      text("JASPER", size = 6, font = "DejaVu Sans:style=Bold", halign = "center", valign = "center", spacing = 1.15);
  }
}
// print orientation: plate face-down on the bed
module top_plate_print() {
  rotate([180, 0, 0]) translate([0, 0, -plate_t]) rotate([-A, 0, 0]) translate([0, 0, -Hf]) top_plate_world();
}

/* ============================ FIT TEST ============================== */
module fit_test() {
  difference() {
    union() {
      cube([90, 34, plate_t]);
      translate([80, 26, 0]) cylinder(d = post_d, h = 14);
    }
    for (i = [0:2]) translate([14 + i * 27, 15, -1]) cylinder(d = btn_hole - 0.3 + i * 0.3, h = plate_t + 2);
    translate([80, 8, -1]) cylinder(d = led_d, h = plate_t + 2);
    translate([80, 26, 4]) cylinder(d = screw_pilot, h = 11);
    for (i = [0:2]) translate([14 + i * 27, 30.5, plate_t - 0.6])
      linear_extrude(1) text(str(btn_hole - 0.3 + i * 0.3), size = 3, font = "DejaVu Sans", halign = "center");
  }
}

/* ============================= PREVIEW ============================== */
module assembly() {
  color("SteelBlue", 0.95) body();
  color("Gainsboro", 0.95) translate([0, 0, 25]) top_plate_world();
  // reference parts
  color("Green") translate([pi_x0, pi_yback - 30, floor_t + pi_stand]) cube([65, 30, pi_pcb]);
  color("DimGray") translate([spk_c[0], wall + 0.2, spk_c[1]]) rotate([-90, 0, 0]) cylinder(d = spk_d, h = spk_depth);
  color("Purple") translate([amp_box[0], amp_box[1], floor_t + 1]) cube([19.4, 17.8, 1.6]);
  for (b = buttons) color("Gold") on_plate(b[0], b[1] + 0, 25 - btn_depth) cylinder(d = 23, h = btn_depth);
}

if (part == "body") body();
else if (part == "top") top_plate_print();
else if (part == "fit_test") fit_test();
else assembly();

echo(str("Outer: ", W, " x ", D, " x ", Hb, " mm; slope ", A, " deg"));
echo(str("Front-row button bottom z = ", ztop(row_f) - btn_depth, "; back-row = ", ztop(row_b) - btn_depth));
