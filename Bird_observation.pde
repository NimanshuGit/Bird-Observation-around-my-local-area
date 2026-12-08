import processing.video.*;  
int cols = 10;
int rows = 10;
float tableW = 800;
float tableH = 600;
float tableX = 175;
float tableY;
float cellW, cellH;

float statusX = 1025;
float statusY;
float statusW = 400;
float statusH = 250;

String[][] obs; 
final int VIEW_TABLE = 0;
final int VIEW_GRAPH = 1;
final int VIEW_EGGS  = 2;
final int VIEW_VIDEO = 3;
final int VIEW_RING  = 4;
int view = VIEW_TABLE;

//colour for the group type
color pigeonCol  = color(79,205,206);    // light blue for the pigeon
color sparrowCol = color(250,163,76);    // light orange for sparrow
color otherCol   = color(147,147,147);   // grey

//  graph  
int firstDay, lastDay;  
int yMax;
float gX = 120, gY = 130, gW = 1360, gH = 560;
float dotD = 18;

//  egg  
int eggCols = 16;
int eggRows = 7;
float eggTop = 90;
float eggAreaBottom = 860;
float eggMinH = 52;      
float eggMaxH = 96;     
float hatchScale = 1.15; 
int minSize, maxSize;


boolean[] eggOn = new boolean[100];      // is this egg still allowed to show?
float[] eggAnim = new float[100];        // 1 = fully shown, 0 = vanished
String filterNote = "";                  // text describing the active filters
boolean asking = false;                  // is the number box open?
int askMode = 0;                         // 1 = at least N, 2 = below N
String typed = "";
String askError = "";

//  video 
Movie mov;
String videoFile = "watermark_video.mp4";   // lives in the sketch's data folder

//  clock ring 
int[] ringOrder;     // observation indexes, sorted by time of day
int ringCount;
float ringCX = 800, ringCY = 475;
float ringIn = 270, ringOut = 365;

void setup() {
  size(1600, 900);
  tableY = (height - tableH) / 2;
  statusY = tableY;
  cellW = tableW / cols;
  cellH = tableH / rows;

  obs = buildObservations();   

  // work out the ranges from the data
  firstDay = Integer.MAX_VALUE;
  lastDay = Integer.MIN_VALUE;
  minSize = Integer.MAX_VALUE;
  maxSize = 0;
  for (int i = 0; i < obs.length; i++) {
    if (obs[i] == null) continue;
    int dn = dayNumber(obs[i][0]);
    firstDay = min(firstDay, dn);
    lastDay = max(lastDay, dn);
    int s = int(obs[i][3]);
    minSize = min(minSize, s);
    maxSize = max(maxSize, s);
  }
  yMax = max(5, ceil(maxSize / 5.0) * 5);

  resetEggs();
  buildRing();

  // load the video 
  File f = new File(dataPath(videoFile));
  if (f.exists()) {
    mov = new Movie(this, videoFile);
  }
}

void draw() {
  background(237,246,250);

  if (view == VIEW_GRAPH) {
    drawGraph();
  } else if (view == VIEW_EGGS) {
    drawEggs();
  } else if (view == VIEW_RING) {
    drawRing();
  } else if (view == VIEW_VIDEO) {
    drawVideo();
  } else {
    int hover = hoveredID();
    drawGrid(hover);
    drawStatus(hover);
  }

  if (view != VIEW_VIDEO) {
    fill(120);
    noStroke();
    textSize(12);
    textAlign(LEFT, BOTTOM);
    text("G = graph     TAB = eggs     T = clock ring     V = video     (press the same key again to go back to the table)", 20, height - 15);
  }

  if (asking) drawPrompt();
}

void movieEvent(Movie m) {
  m.read();
}



void keyPressed() {
  
  if (asking) {
    if (key == ESC) {
      key = 0;          
      asking = false;
    } else {
      handleTyping();
    }
    return;
  }

  // ALT for opening the greater than value lookout in egg view
  if (key == CODED) {
    if (keyCode == ALT && view == VIEW_EGGS) startAsking(1);
    return;
  }

  if (key == '/' && view == VIEW_EGGS) startAsking(2);

  if (key == 'r' || key == 'R') resetEggs();

  if (key == 'g' || key == 'G') setView(view == VIEW_GRAPH ? VIEW_TABLE : VIEW_GRAPH);
  if (key == TAB)               setView(view == VIEW_EGGS  ? VIEW_TABLE : VIEW_EGGS);
  if (key == 't' || key == 'T') setView(view == VIEW_RING  ? VIEW_TABLE : VIEW_RING);
  if (key == 'v' || key == 'V') setView(view == VIEW_VIDEO ? VIEW_TABLE : VIEW_VIDEO);
}

void setView(int newView) {
  if (mov != null) {
    if (view == VIEW_VIDEO && newView != VIEW_VIDEO) mov.pause();
    if (newView == VIEW_VIDEO) {
      mov.jump(0);
      mov.play();
    }
  }
  view = newView;
}

void startAsking(int mode) {
  asking = true;
  askMode = mode;
  typed = "";
  askError = "";
}

void handleTyping() {
  if (key >= '0' && key <= '9') {
    if (typed.length() < 2) typed += key;
    askError = "";
  } else if (key == BACKSPACE) {
    if (typed.length() > 0) typed = typed.substring(0, typed.length() - 1);
    askError = "";
  } else if (key == ENTER || key == RETURN) {
    if (typed.length() == 0) {
      askError = "Type a number first.";
      return;
    }
    int v = int(typed);
    if (v < 0 || v > 40) {
      askError = "Please enter a number between 0 and 40.";
      typed = "";
      return;
    }
    applyFilter(v, askMode);
    asking = false;
  }
}


// "08/10/2026" this is where the date which goes up by 1 each day
int dayNumber(String dmy) {
  String[] p = split(dmy, '/');
  return (int) java.time.LocalDate.of(int(p[2]), int(p[1]), int(p[0])).toEpochDay();
}

// day number is "8/10"
String dayLabel(int dn) {
  java.time.LocalDate d = java.time.LocalDate.ofEpochDay(dn);
  return d.getDayOfMonth() + "/" + d.getMonthValue();
}

// time of day as hours on a 24h 
float obsHour(String[] d) {
  String[] t = split(d[1], ':');
  float hr = int(t[0]) + int(t[1]) / 60.0;
  if (hr < 8) hr += 12;
  return hr;
}

// returns the list of colours for a bird type string
int[] colorsFor(String birdType) {
  String s = birdType.toLowerCase();
  IntList list = new IntList();
  if (s.contains("pigeon"))  list.append(pigeonCol);
  if (s.contains("sparrow")) list.append(sparrowCol);
  if (s.contains("other"))   list.append(otherCol);
  if (list.size() == 0)      list.append(color(150));   // unknown
  return list.array();
}

//   TABLE VIEW  

int hoveredID() {
  if (mouseX < tableX || mouseX >= tableX + tableW) return -1;
  if (mouseY < tableY || mouseY >= tableY + tableH) return -1;
  int c = int((mouseX - tableX) / cellW);
  int r = int((mouseY - tableY) / cellH);
  return r * cols + c + 1;
}

void drawGrid(int hover) {
  strokeWeight(1);
  stroke(190);
  for (int id = 1; id <= rows * cols; id++) {
    if (id == hover) fill(108,134,51);
    else if (obs[id - 1] != null) fill(227,234,213);
    else fill(246,250,237);
    rect(cellX(id), cellY(id), cellW, cellH);
  }
  noFill();
  stroke(80);
  strokeWeight(2);
  rect(tableX, tableY, tableW, tableH);
}

void drawStatus(int hover) {
  fill(255);
  stroke(80);
  strokeWeight(2);
  rect(statusX, statusY, statusW, statusH);

  fill(40);
  noStroke();
  textAlign(LEFT, TOP);
  textSize(16);
  textLeading(15);

  if (hover == -1) {
    text("Move the mouse over the table", statusX + 14, statusY + 14);
    return;
  }

  String[] d = obs[hover - 1];
  if (d == null) {
    text("Observation " + hover + ": no data yet", statusX + 14, statusY + 14);
    return;
  }

  for (int i = 0; i < labels.length; i++) {
    float y = statusY + 10 + i * 33;
    text(labels[i] + " := " + d[i], statusX + 14, y, statusW - 28, 33);
  }
}

float cellX(int id) {
  return tableX + ((id - 1) % cols) * cellW;
}

float cellY(int id) {
  return tableY + ((id - 1) / cols) * cellH;
}

//  GRAPH VIEW 
void drawGraph() {
  int days = lastDay - firstDay + 1;
  float colW = gW / days;

  fill(40);
  noStroke();
  textAlign(CENTER, CENTER);
  textSize(26);
  text("Bird observations: group size per date", width / 2, 55);

  fill(255);
  stroke(200);
  strokeWeight(1);
  rect(gX, gY, gW, gH);

  textSize(12);
  for (int v = 0; v <= yMax; v += 5) {
    float y = map(v, 0, yMax, gY + gH, gY);
    stroke(230);
    line(gX, y, gX + gW, y);
    fill(80);
    noStroke();
    textAlign(RIGHT, CENTER);
    text(v, gX - 10, y);
  }

  for (int i = 0; i < days; i++) {
    float cx = gX + (i + 0.5) * colW;
    stroke(240);
    line(cx, gY, cx, gY + gH);
    fill(80);
    noStroke();
    textAlign(CENTER, TOP);
    text(dayLabel(firstDay + i), cx, gY + gH + 10);
  }

  fill(40);
  textSize(14);
  textAlign(CENTER, CENTER);
  text("Date (day/month, 2026)", gX + gW / 2, gY + gH + 50);
  pushMatrix();
  translate(55, gY + gH / 2);
  rotate(-HALF_PI);
  text("Number of birds", 0, 0);
  popMatrix();

  int hoverDot = -1;
  for (int i = 0; i < obs.length; i++) {
    if (obs[i] == null) continue;
    float x = dotX(obs[i], colW);
    float y = dotY(obs[i]);
    if (dist(mouseX, mouseY, x, y) < dotD / 2 + 2) hoverDot = i;
    drawDot(x, y, dotD, colorsFor(obs[i][2]));
  }

  drawLegend();
  if (hoverDot != -1) drawTooltip(hoverDot);
}

float dotX(String[] d, float colW) {
  float centre = gX + (dayNumber(d[0]) - firstDay + 0.5) * colW;
  float offset = map(obsHour(d), 11, 18, -0.38, 0.38) * colW;
  return centre + offset;
}

float dotY(String[] d) {
  return map(int(d[3]), 0, yMax, gY + gH, gY);
}

void drawDot(float x, float y, float d, int[] cs) {
  stroke(255);
  strokeWeight(1);
  if (cs.length == 1) {
    fill(cs[0]);
    ellipse(x, y, d, d);
  } else {
    for (int i = 0; i < cs.length; i++) {
      fill(cs[i]);
      float a1 = -HALF_PI + TWO_PI * i / cs.length;
      float a2 = -HALF_PI + TWO_PI * (i + 1) / cs.length;
      arc(x, y, d, d, a1, a2, PIE);
    }
  }
}

void drawLegend() {
  float ly = 790;
  float lx = 220;
  textSize(13);
  textAlign(LEFT, CENTER);

  drawDot(lx, ly, dotD, new int[] { pigeonCol });
  fill(40); noStroke();
  text("Pigeon", lx + 16, ly);

  lx += 130;
  drawDot(lx, ly, dotD, new int[] { sparrowCol });
  fill(40); noStroke();
  text("Sparrow", lx + 16, ly);

  lx += 130;
  drawDot(lx, ly, dotD, new int[] { otherCol });
  fill(40); noStroke();
  text("Other birds", lx + 16, ly);

  lx += 170;
  drawDot(lx, ly, dotD, new int[] { pigeonCol, sparrowCol });
  fill(40); noStroke();
  text("Two types seen together = split dot", lx + 16, ly);
}

void drawTooltip(int i) {
  String[] d = obs[i];
  String msg = d[0] + "  " + d[1] + "\n" + d[2] + "\ngroup size: " + d[3];
  float w = 220, h = 62;
  float tx = constrain(mouseX + 14, 0, width - w - 5);
  float ty = constrain(mouseY - h - 10, 5, height - h - 5);
  fill(255);
  stroke(80);
  strokeWeight(1);
  rect(tx, ty, w, h);
  fill(40);
  noStroke();
  textAlign(LEFT, TOP);
  textSize(12);
  textLeading(16);
  text(msg, tx + 8, ty + 8);
}

// VIDEO code  

void drawVideo() {
  background(0);
  fill(255);
  noStroke();
  textAlign(CENTER, CENTER);

  if (mov == null) {
    textSize(18);
    text("Video not found. Put " + videoFile + " in the sketch's data folder.", width / 2, height / 2);
  } else if (mov.width > 0) {
    // fit the video to the screen without stretching it
    float s = min(width / (float) mov.width, height / (float) mov.height);
    float w = mov.width * s;
    float h = mov.height * s;
    image(mov, (width - w) / 2, (height - h) / 2, w, h);
  }

  fill(160);
  textSize(12);
  textAlign(LEFT, BOTTOM);
  boolean done = mov != null && mov.duration() > 0 && mov.time() >= mov.duration() - 0.1;
  text(done ? "Video finished. Press V to go back." : "V = close the video", 20, height - 15);
}

//   EGG View

void drawEggs() {
  fill(40);
  noStroke();
  textAlign(CENTER, CENTER);
  textSize(22);
  text("Bird observation eggs", width / 2, 38);

  // how many eggs are still showing
  int shown = 0, total = 0;
  for (int i = 0; i < obs.length; i++) {
    if (obs[i] == null) continue;
    total++;
    if (eggOn[i]) shown++;
  }

  textSize(12);
  fill(110);
  if (filterNote.length() > 0) {
    text("Showing " + shown + " of " + total + " eggs (group size " + filterNote + ").  Press R to bring them all back.", width / 2, 64);
  } else {
    text("One egg per observation. A bigger egg means a bigger group. Hover over an egg to hatch it.", width / 2, 64);
  }

  textAlign(LEFT, BOTTOM);
  text("ALT = keep groups of at least N     / = keep groups below N     R = reset the eggs", 20, height - 35);

  
  for (int i = 0; i < obs.length; i++) {
    float target = eggOn[i] ? 1 : 0;
    eggAnim[i] += (target - eggAnim[i]) * 0.2;
    if (abs(target - eggAnim[i]) < 0.01) eggAnim[i] = target;
  }

  int hover = asking ? -1 : hoveredEgg();

  for (int i = 0; i < obs.length; i++) {
    float cx = eggCX(i);
    float by = eggBottom(i);
    if (obs[i] == null) {
      drawEmptyEgg(cx, by);
      continue;
    }
    if (i == hover) continue;   
    float s = eggAnim[i];
    if (s < 0.03) continue;     
    float h = eggHeight(obs[i]) * s;
    drawEgg(cx, by, eggWidth(h), h, colorsFor(obs[i][2]));
  }

  if (hover != -1) {
    String[] d = obs[hover];
    float h = eggHeight(d) * hatchScale;
    drawHatched(eggCX(hover), eggBottom(hover), eggWidth(h), h, colorsFor(d[2]));

    fill(40);
    noStroke();
    textAlign(CENTER, CENTER);
    textSize(14);
    text("Observation " + (hover + 1) + ":  " + d[2] + "  |  group of " + d[3], width / 2, 878);
  }
}

//  egg funcation

void resetEggs() {
  for (int i = 0; i < eggOn.length; i++) eggOn[i] = true;
  filterNote = "";
}



void applyFilter(int value, int mode) {
  for (int i = 0; i < obs.length; i++) {
    if (obs[i] == null) continue;
    int s = int(obs[i][3]);
    if (mode == 1 && s < value)  eggOn[i] = false;
    if (mode == 2 && s >= value) eggOn[i] = false;
  }
  String part = (mode == 1 ? "at least " : "below ") + value;
  filterNote += (filterNote.length() > 0 ? ", then " : "") + part;
}

void drawPrompt() {
  fill(0, 120);
  noStroke();
  rect(0, 0, width, height);

  float bw = 560, bh = 200;
  float bx = width / 2 - bw / 2;
  float by = height / 2 - bh / 2;

  fill(255);
  stroke(80);
  strokeWeight(2);
  rect(bx, by, bw, bh, 8);

  fill(40);
  noStroke();
  textAlign(CENTER, TOP);
  textSize(18);
  text(askMode == 1 ? "Keep groups of AT LEAST this many birds" : "Keep groups of BELOW this many birds", width / 2, by + 20);

  textSize(13);
  fill(110);
  text("Type a number from 0 to 40, then press ENTER   (ESC to cancel)", width / 2, by + 52);

  fill(250, 245, 235);
  stroke(80);
  strokeWeight(1.5);
  rect(width / 2 - 60, by + 85, 120, 44);

  fill(40);
  noStroke();
  textSize(24);
  textAlign(CENTER, CENTER);
  text(typed + ((frameCount / 30) % 2 == 0 ? "|" : ""), width / 2, by + 107);

  if (askError.length() > 0) {
    fill(200, 50, 50);
    textSize(13);
    textAlign(CENTER, TOP);
    text(askError, width / 2, by + 150);
  }
}

// layout 

float eggCellW() { return width / (float) eggCols; }
float eggCellH() { return (eggAreaBottom - eggTop) / eggRows; }



float eggCX(int i) {
  int r = i / eggCols;
  int c = i % eggCols;
  int inRow = min(eggCols, obs.length - r * eggCols);
  float xOff = (eggCols - inRow) * eggCellW() / 2;
  return xOff + (c + 0.5) * eggCellW();
}


float eggBottom(int i) {
  int r = i / eggCols;
  return eggTop + (r + 1) * eggCellH() - 8;
}



float eggHeight(String[] d) {
  if (maxSize == minSize) return (eggMinH + eggMaxH) / 2;
  return map(int(d[3]), minSize, maxSize, eggMinH, eggMaxH);
}

float eggWidth(float h) {
  return h * 0.76;
}



int hoveredEgg() {
  int best = -1;
  float bestD = 1;
  for (int i = 0; i < obs.length; i++) {
    if (obs[i] == null) continue;
    if (eggAnim[i] < 0.9) continue;
    float h = eggHeight(obs[i]);
    float w = eggWidth(h);
    float cy = eggBottom(i) - h / 2;
    float nx = (mouseX - eggCX(i)) / (w / 2);
    float ny = (mouseY - cy) / (h / 2);
    float dd = nx * nx + ny * ny;
    if (dd <= bestD) {
      bestD = dd;
      best = i;
    }
  }
  return best;
}

//  shapes 


void eggShape(float cx, float cy, float w, float h) {
  beginShape();
  for (int k = 0; k < 60; k++) {
    float t = TWO_PI * k / 60;
    float v = cos(t);
    vertex(cx + (w / 2) * sin(t) * (1 - 0.2 * v), cy - (h / 2) * v);
  }
  endShape(CLOSE);
}


float eggHalfWidth(float w, float v) {
  return (w / 2) * sqrt(max(0, 1 - v * v)) * (1 - 0.2 * v);
}


void clipBand(float cx, float w, int i, int n, float yTop, float yBot) {
  float x0 = cx - w / 2 - 4;
  float bw = (w + 8) / n;
  clip(x0 + i * bw, yTop, bw + (i < n - 1 ? 1 : 0), yBot - yTop);
}

void drawEmptyEgg(float cx, float by) {
  noFill();
  stroke(215);
  strokeWeight(1);
  eggShape(cx, by - 20, 30, 40);
}


void drawEgg(float cx, float by, float w, float h, int[] cs) {
  float cy = by - h / 2;
  int n = cs.length;

  noStroke();
  for (int i = 0; i < n; i++) {
    fill(cs[i]);
    clipBand(cx, w, i, n, cy - h / 2 - 3, by + 3);
    eggShape(cx, cy, w, h);
  }
  noClip();

  noFill();
  stroke(40, 150);
  strokeWeight(1.2);
  eggShape(cx, cy, w, h);

  noStroke();
  fill(255, 70);
  ellipse(cx - w * 0.17, cy - h * 0.22, w * 0.16, h * 0.22);
}


void shellShape(float cx, float cy, float w, float h) {
  float v0 = -0.06;
  float y0 = cy - (h / 2) * v0;
  float hw0 = eggHalfWidth(w, v0);
  float[] tooth = { 0.14, 0.09, 0.17 };

  beginShape();
  for (int j = 0; j <= 6; j++) {
    float x = cx - hw0 + j * (2 * hw0 / 6);
    float y;
    if (j % 2 == 1) y = y0 - tooth[(j - 1) / 2] * h;
    else if (j == 0 || j == 6) y = y0;
    else y = y0 + 0.02 * h;
    vertex(x, y);
  }
  for (int k = 0; k <= 20; k++) {
    float v = lerp(v0, -1, k / 20.0);
    vertex(cx + eggHalfWidth(w, v), cy - (h / 2) * v);
  }
  for (int k = 20; k >= 0; k--) {
    float v = lerp(v0, -1, k / 20.0);
    vertex(cx - eggHalfWidth(w, v), cy - (h / 2) * v);
  }
  endShape(CLOSE);
}

// the hatched egg: back shell, chick, then the front shell with a cracked edge
void drawHatched(float cx, float by, float w, float h, int[] cs) {
  float cy = by - h / 2;
  int n = cs.length;

  // 1. back of the shell (darker), only the part below the crack line
  noStroke();
  for (int i = 0; i < n; i++) {
    fill(lerpColor(cs[i], color(0), 0.3));
    clipBand(cx, w, i, n, cy - 0.12 * h, by + 3);
    eggShape(cx, cy, w, h);
  }
  noClip();

  // 2. the chick
  noStroke();
  fill(255, 204, 77);
  ellipse(cx, cy - 0.14 * h, 0.84 * w, 0.74 * h);

  // tuft of feathers on top
  pushMatrix();
  translate(cx - 0.05 * w, cy - 0.53 * h);
  rotate(-0.5);
  ellipse(0, 0, 0.17 * w, 0.06 * h);
  popMatrix();
  pushMatrix();
  translate(cx + 0.06 * w, cy - 0.53 * h);
  rotate(0.4);
  ellipse(0, 0, 0.15 * w, 0.055 * h);
  popMatrix();

  // eyes
  fill(102, 33, 19);
  ellipse(cx - 0.21 * w, cy - 0.20 * h, 0.11 * w, 0.11 * w);
  ellipse(cx + 0.21 * w, cy - 0.20 * h, 0.11 * w, 0.11 * w);

  // beak
  fill(244, 144, 12);
  ellipse(cx, cy - 0.07 * h, 0.24 * w, 0.13 * h);

  // 3. front of the shell with the zigzag crack
  noStroke();
  for (int i = 0; i < n; i++) {
    fill(cs[i]);
    clipBand(cx, w, i, n, cy - h / 2 - 5, by + 3);
    shellShape(cx, cy, w, h);
  }
  noClip();

  noFill();
  stroke(40, 150);
  strokeWeight(1.2);
  shellShape(cx, cy, w, h);
}

//   CLOCK RING VIEW  


void buildRing() {
  IntList idx = new IntList();
  for (int i = 0; i < obs.length; i++) {
    if (obs[i] != null) idx.append(i);
  }
  ringCount = idx.size();
  ringOrder = idx.array();


  for (int a = 1; a < ringCount; a++) {
    int cur = ringOrder[a];
    float tk = obsHour(obs[cur]);
    int b = a - 1;
    while (b >= 0 && obsHour(obs[ringOrder[b]]) > tk) {
      ringOrder[b + 1] = ringOrder[b];
      b--;
    }
    ringOrder[b + 1] = cur;
  }
}


float segAngle(float j) {
  return -HALF_PI + TWO_PI * j / ringCount;
}

String hourLabel(int h) {
  if (h < 12) return h + " am";
  if (h == 12) return "12 pm";
  return (h - 12) + " pm";
}

void drawRing() {
  fill(40);
  noStroke();
  textAlign(CENTER, CENTER);
  textSize(22);
  text("Bird clock ring: which birds, at what time", width / 2, 34);

  int hover = hoveredSegment();


  for (int j = 0; j < ringCount; j++) {
    if (j == hover) continue;
    drawSegment(j, ringIn, ringOut, false);
  }
  if (hover != -1) drawSegment(hover, ringIn - 6, ringOut + 14, true);


  int gStart = 0;
  for (int j = 1; j <= ringCount; j++) {
    boolean newGroup = (j == ringCount) || int(obsHour(obs[ringOrder[j]])) != int(obsHour(obs[ringOrder[gStart]]));
    if (newGroup) {
      float aStart = segAngle(gStart);
      float aMid = segAngle((gStart + j) / 2.0);
      stroke(120);
      strokeWeight(1.5);
      line(ringCX + (ringOut + 4) * cos(aStart), ringCY + (ringOut + 4) * sin(aStart),
           ringCX + (ringOut + 20) * cos(aStart), ringCY + (ringOut + 20) * sin(aStart));
      fill(60);
      noStroke();
      textSize(14);
      textAlign(CENTER, CENTER);
      text(hourLabel(int(obsHour(obs[ringOrder[gStart]]))),
           ringCX + (ringOut + 42) * cos(aMid), ringCY + (ringOut + 42) * sin(aMid));
      gStart = j;
    }
  }

  drawRingCentre(hover);
  drawRingLegend();
}

void drawSegment(int j, float r1, float r2, boolean hovered) {
  float a1 = segAngle(j);
  float a2 = segAngle(j + 1);
  int[] cs = colorsFor(obs[ringOrder[j]][2]);
  int n = cs.length;

  if (hovered) noStroke();
  else {
    stroke(250, 245, 235);
    strokeWeight(1);
  }
  
  for (int b = 0; b < n; b++) {
    fill(cs[b]);
    annularSector(ringCX, ringCY, lerp(r1, r2, b / (float) n), lerp(r1, r2, (b + 1) / (float) n), a1, a2);
  }
  if (hovered) {
    noFill();
    stroke(40);
    strokeWeight(2);
    annularSector(ringCX, ringCY, r1, r2, a1, a2);
  }
}


void annularSector(float cx, float cy, float r1, float r2, float a1, float a2) {
  int steps = max(2, ceil((a2 - a1) / 0.04));
  beginShape();
  for (int k = 0; k <= steps; k++) {
    float a = lerp(a1, a2, k / (float) steps);
    vertex(cx + r2 * cos(a), cy + r2 * sin(a));
  }
  for (int k = steps; k >= 0; k--) {
    float a = lerp(a1, a2, k / (float) steps);
    vertex(cx + r1 * cos(a), cy + r1 * sin(a));
  }
  endShape(CLOSE);
}


int hoveredSegment() {
  if (ringCount == 0) return -1;
  float dx = mouseX - ringCX;
  float dy = mouseY - ringCY;
  float r = sqrt(dx * dx + dy * dy);
  if (r < ringIn - 6 || r > ringOut + 14) return -1;
  float a = atan2(dy, dx) + HALF_PI;   
  if (a < 0) a += TWO_PI;
  return min(ringCount - 1, int(a / TWO_PI * ringCount));
}


void drawRingCentre(int hover) {
  fill(40);
  noStroke();
  textAlign(CENTER, TOP);

  if (hover == -1) {
    textSize(16);
    text("Hover over a segment", ringCX - 200, ringCY - 70, 400, 30);
    textSize(13);
    fill(110);
    text("Each segment is one observation. They run clockwise in the order of the time of day they were recorded.", ringCX - 190, ringCY - 30, 380, 80);
    return;
  }

  int id = ringOrder[hover];
  String[] d = obs[id];
  textSize(16);
  text("Observation " + (id + 1), ringCX - 200, ringCY - 135, 400, 30);
  textSize(14);
  for (int i = 0; i < labels.length; i++) {
    text(labels[i] + ": " + d[i], ringCX - 200, ringCY - 100 + i * 34, 400, 34);
  }
}

void drawRingLegend() {
  float lx = 1290;
  float ly = 360;
  textSize(13);
  textAlign(LEFT, CENTER);

  drawDot(lx, ly, dotD, new int[] { pigeonCol });
  fill(40); noStroke();
  text("Pigeon", lx + 16, ly);

  ly += 34;
  drawDot(lx, ly, dotD, new int[] { sparrowCol });
  fill(40); noStroke();
  text("Sparrow", lx + 16, ly);

  ly += 34;
  drawDot(lx, ly, dotD, new int[] { otherCol });
  fill(40); noStroke();
  text("Other birds", lx + 16, ly);

  ly += 40;
  fill(110);
  textAlign(LEFT, TOP);
  text("A segment split into bands means several types were seen together.", lx - 9, ly, 270, 60);
}
