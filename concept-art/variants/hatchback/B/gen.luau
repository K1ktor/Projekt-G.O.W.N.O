-- Vlog Hatchback — "Street tuner hot hatch" (variant B)
local G = {}

local function hx(c) c=c:gsub("#","") return tonumber(c:sub(1,2),16),tonumber(c:sub(3,4),16),tonumber(c:sub(5,6),16) end
local function toHex(r,g,b)
  local function cl(v) return math.max(0,math.min(255,math.floor(v+0.5))) end
  return string.format("#%02x%02x%02x",cl(r),cl(g),cl(b))
end
local function shade(c,f) local r,g,b=hx(c) return toHex(r*f,g*f,b*f) end

function G.build(params)
  local col = params.color or "#E63C3C"
  local acc = params.accent or "#FFFFFF"
  local dark, black = "#1d1d22", "#121214"
  local tint, tintT = "#16202c", 0.3
  local parts = {}
  local function P(n,s,size,p,c,m,r,t,g)
    table.insert(parts,{n=n,s=s,size=size,p=p,c=c,m=m or "SmoothPlastic",r=r,t=t,g=g or "body"})
  end

  -- WHEELS (fixed layout)
  for _,sx in ipairs({-1,1}) do for _,sz in ipairs({-1,1}) do
    local x, z, y = 3.0*sx, 3.4*sz, 1.4
    local tag = (sz<0 and "F" or "R")..(sx<0 and "R" or "L")
    P("Tyre"..tag,"Cylinder",{1.1,2.8,2.8},{x,y,z},black,"SmoothPlastic",nil,nil,"wheel")
    P("Rim"..tag,"Cylinder",{0.14,2.05,2.05},{sx*3.49,y,z},"#2a2c31","Metal",nil,nil,"wheel")
    for i=0,2 do
      P("Spoke"..tag..i,"Block",{0.08,1.95,0.2},{sx*3.57,y,z},"#c9ccd2","Metal",{i*60+15,0,0},nil,"wheel")
    end
    P("Hub"..tag,"Cylinder",{0.14,0.55,0.55},{sx*3.62,y,z},acc,"SmoothPlastic",nil,nil,"wheel")
  end end

  -- LOWER BODY
  P("Tub","Block",{4.7,2.45,11.8},{0,1.825,0},col)
  P("FrontBumper","Block",{7.1,2.45,0.75},{0,1.825,-5.525},col)
  P("RearBumper","Block",{7.1,2.45,0.75},{0,1.825,5.525},col)
  P("Doors","Block",{7.1,2.25,3.3},{0,1.925,0},col)
  P("Deck","Block",{7.0,0.45,11.3},{0,3.275,0.25},col)
  P("Nose","Wedge",{7.0,0.45,0.5},{0,3.275,-5.65},col)
  for _,sx in ipairs({-1,1}) do
    P("SideSkirt","Block",{0.3,0.35,3.6},{sx*3.55,0.675,0},acc)
    for _,sz in ipairs({-1,1}) do
      P("FlareBulge","Block",{1.25,0.22,3.0},{sx*3.05,3.6,sz*3.4},shade(col,0.92))
    end
  end
  P("Splitter","Block",{7.2,0.15,0.6},{0,0.5,-5.95},black)
  P("SplitterLip","Block",{7.2,0.07,0.08},{0,0.6,-6.2},acc,"Neon")
  P("RoofLip","Wedge",{4.5,0.25,0.6},{0,6.92,4.15},black)
  P("Diffuser","Block",{4.2,0.45,0.35},{0,0.85,5.95},black)
  for _,sx in ipairs({-1,1}) do
    P("ExhaustTip","Cylinder",{0.45,0.6,0.6},{sx*0.75,0.95,6.0},"#cfd2d8","Metal",{0,90,0})
    P("ExhaustHole","Cylinder",{0.47,0.38,0.38},{sx*0.75,0.95,6.0},black,"SmoothPlastic",{0,90,0})
  end
  P("Underglow","Block",{4.6,0.1,10.6},{0,0.45,0},acc,"Neon")
  for _,sx in ipairs({-1,1}) do
    P("SkirtGlow","Block",{0.22,0.12,3.4},{sx*3.4,0.43,0},acc,"Neon")
    P("ShoulderStripe","Block",{0.04,0.18,11.2},{sx*3.52,3.28,0.25},acc)
    P("HoodVent","Block",{0.9,0.06,0.9},{sx*1.6,3.53,-3.1},black)
  end

  -- FRONT FACE
  P("Grille","Block",{3.0,0.9,0.08},{0,2.35,-5.93},black)
  P("Intake","Block",{5.0,0.45,0.08},{0,1.25,-5.93},black)
  for _,sx in ipairs({-1,1}) do
    P("HeadlightHousing","Block",{1.7,0.6,0.08},{sx*2.55,2.6,-5.93},black,"SmoothPlastic",{0,0,-sx*10})
    P("Headlight","Block",{1.4,0.22,0.1},{sx*2.6,2.68,-5.94},"#e8f6ff","Neon",{0,0,-sx*10})
    P("Taillight","Block",{1.4,0.4,0.08},{sx*2.55,2.6,5.93},"#ff1a2e","Neon",{0,0,sx*8})
  end
  P("TailBar","Block",{3.4,0.12,0.08},{0,2.6,5.93},"#ff1a2e","Neon")

  -- CABIN
  P("CabinSide","Block",{4.6,0.5,6.95},{0,3.75,2.025},col)
  P("Windshield","Block",{4.3,3.31,0.12},{0,5.0,-0.9},tint,"Glass",{28.9,0,0},tintT)
  P("HatchGlass","Block",{4.3,3.18,0.12},{0,5.03,5.0},tint,"Glass",{-26.2,0,0},tintT)
  P("Roof","Block",{4.5,0.35,4.7},{0,6.625,2.1},col)
  for _,sx in ipairs({-1,1}) do
    P("SideGlass","Block",{0.1,2.45,4.4},{sx*2.15,5.225,2.1},tint,"Glass",nil,tintT)
    P("SideGlassF","Wedge",{0.1,2.45,1.35},{sx*2.15,5.225,-0.775},tint,"Glass",nil,tintT)
    P("SideGlassR","Wedge",{0.1,2.45,1.2},{sx*2.15,5.225,4.9},tint,"Glass",{0,180,0},tintT)
    P("APillar","Block",{0.22,3.31,0.22},{sx*2.2,5.0,-0.9},col,"SmoothPlastic",{28.9,0,0})
    P("BPillar","Block",{0.22,2.45,0.3},{sx*2.2,5.225,1.6},black)
    P("CPillar","Block",{0.22,3.18,0.22},{sx*2.2,5.03,5.0},col,"SmoothPlastic",{-26.2,0,0})
    P("Mirror","Block",{0.55,0.35,0.6},{sx*2.55,4.35,-1.0},black)
  end

  -- STRIPES
  for _,sx in ipairs({-1,1}) do
    P("StripeHood","Block",{0.45,0.04,3.75},{sx*0.45,3.52,-3.525},acc)
    P("StripeRoof","Block",{0.45,0.04,4.7},{sx*0.45,6.82,2.1},acc)
    P("StripeTail","Block",{0.45,0.04,0.3},{sx*0.45,3.52,5.75},acc)
  end

  -- WING
  for _,sx in ipairs({-1,1}) do
    P("WingPost","Block",{0.18,3.4,0.4},{sx*1.8,5.2,5.75},black)
    P("WingEndplate","Block",{0.12,0.55,1.3},{sx*2.85,6.95,5.7},acc)
  end
  P("Wing","Block",{5.6,0.15,1.25},{0,6.98,5.7},black,"SmoothPlastic",{-8,0,0})

  return { id = params.id, title = "Vlog Hatchback", parts = parts }
end

G.samples = {
  { id = "hatch_red", color = "#E63C3C", accent = "#FFFFFF" },
  { id = "hatch_midnight", color = "#1E2230", accent = "#00E5FF" },
  { id = "hatch_blue", color = "#2F6BFF", accent = "#FFB400" },
}
return G
