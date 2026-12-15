// Staszek PartSpec -> THREE.Group. Shared by local renderer and the gallery.
(function(g){
const D=Math.PI/180;
const MAT={SmoothPlastic:[.45,0],Plastic:[.6,0],Neon:[1,0],Metal:[.3,.45],DiamondPlate:[.4,.4],Foil:[.25,.5],Glass:[.05,.1],Wood:[.8,0],WoodPlanks:[.85,0],Fabric:[.95,0],Concrete:[.95,0],Brick:[.95,0],Marble:[.25,0],Granite:[.7,0],Slate:[.85,0],Cobblestone:[.95,0],Sand:[1,0],Grass:[1,0],Ice:[.1,0],ForceField:[.3,0],Rubber:[.9,0],Leather:[.7,0]};
function wedgeGeo(){ // Roblox WedgePart: full bottom, tall face at +Z (back), slope faces -Z/up
  const g=new THREE.BufferGeometry();
  const v=[ -.5,-.5,-.5, .5,-.5,-.5, .5,-.5,.5, -.5,-.5,.5, -.5,.5,.5, .5,.5,.5 ];
  const idx=[0,2,1, 0,3,2,  3,5,2, 3,4,5,  0,1,5, 0,5,4,  0,4,3,  1,2,5];
  const pos=[];for(const i of idx)pos.push(v[i*3],v[i*3+1],v[i*3+2]);
  g.setAttribute('position',new THREE.Float32BufferAttribute(pos,3));g.computeVertexNormals();return g;}
function cornerGeo(){ // Roblox CornerWedgePart: apex at (+X? ) top corner at (+.5,.5,-.5)
  const g=new THREE.BufferGeometry();
  const v=[ -.5,-.5,-.5, .5,-.5,-.5, .5,-.5,.5, -.5,-.5,.5, .5,.5,-.5 ];
  const idx=[0,2,1, 0,3,2, 0,1,4, 1,2,4, 2,3,4, 3,0,4];
  const pos=[];for(const i of idx)pos.push(v[i*3],v[i*3+1],v[i*3+2]);
  g.setAttribute('position',new THREE.Float32BufferAttribute(pos,3));g.computeVertexNormals();return g;}
function build(spec){
  const grp=new THREE.Group();
  for(const p of spec.parts){
    const [sx,sy,sz]=p.size; let geo,scale=[sx,sy,sz];
    const s=p.s||'Block';
    if(s==='Ball'){const d=Math.min(sx,sy,sz);geo=new THREE.SphereGeometry(.5,28,18);scale=[d,d,d];}
    else if(s==='Ellipsoid'){geo=new THREE.SphereGeometry(.5,28,18);}
    else if(s==='Cylinder'){const d=Math.min(sy,sz);geo=new THREE.CylinderGeometry(.5,.5,1,28);geo.rotateZ(Math.PI/2);scale=[sx,d,d];}
    else if(s==='Wedge')geo=wedgeGeo();
    else if(s==='CornerWedge')geo=cornerGeo();
    else geo=new THREE.BoxGeometry(1,1,1);
    const m=p.m||'SmoothPlastic', mp=MAT[m]||MAT.Plastic, t=p.t||0;
    const col=new THREE.Color(p.c||'#a3a2a5');
    let mat;
    if(m==='Neon'){mat=new THREE.MeshBasicMaterial({color:col,toneMapped:false});}
    else mat=new THREE.MeshStandardMaterial({color:col,roughness:mp[0],metalness:mp[1]});
    if(m==='Glass'&&t===0){mat.transparent=true;mat.opacity=.75;}
    if(m==='ForceField'){mat.transparent=true;mat.opacity=.35;}
    if(t>0){mat.transparent=true;mat.opacity=1-t;mat.depthWrite=t<.5;}
    if(t>=1)continue;
    if(s==='Wedge'||s==='CornerWedge')mat.side=THREE.DoubleSide;
    const mesh=new THREE.Mesh(geo,mat);
    mesh.scale.set(...scale);
    mesh.position.set(...p.p);
    const r=p.r||[0,0,0];mesh.rotation.set(r[0]*D,r[1]*D,r[2]*D,'XYZ');
    mesh.castShadow=m!=='Neon'&&t<.5;mesh.receiveShadow=true;
    if(m==='Neon'&&p.glow!==false){const l=new THREE.PointLight(col,.35,Math.max(sx,sy,sz)*3+4);l.position.copy(mesh.position);grp.add(l);}
    grp.add(mesh);
  }
  return grp;
}
function stage(scene){
  scene.background=new THREE.Color('#8fb3d6');scene.fog=new THREE.Fog('#8fb3d6',120,300);
  scene.add(new THREE.HemisphereLight('#e8f0ff','#4a5560',.55));
  const sun=new THREE.DirectionalLight('#fff3dc',.85);sun.position.set(30,60,-40);sun.castShadow=true;
  sun.shadow.mapSize.set(2048,2048);sun.shadow.bias=-0.0005;sun.shadow.normalBias=0.02;const c=sun.shadow.camera;c.left=c.bottom=-40;c.right=c.top=40;c.far=200;
  scene.add(sun);scene.userData.sun=sun;
  const gnd=new THREE.Mesh(new THREE.PlaneGeometry(400,400),new THREE.MeshStandardMaterial({color:'#4b545c',roughness:1}));
  gnd.rotation.x=-Math.PI/2;gnd.receiveShadow=true;scene.add(gnd);scene.userData.gnd=gnd;
}
function bounds(grp){const b=new THREE.Box3().setFromObject(grp);const s=new THREE.Vector3(),c=new THREE.Vector3();b.getSize(s);b.getCenter(c);return{size:s,center:c,box:b};}
function fit(scene,center,rad,box){const gnd=scene.userData.gnd;if(gnd)gnd.position.y=box.min.y-0.02;scene.fog.near=Math.max(120,rad*4);scene.fog.far=Math.max(300,rad*10);gnd.scale.set(Math.max(1,rad/60),Math.max(1,rad/60),1);
  const sun=scene.userData.sun,c=sun.shadow.camera,e=Math.max(40,rad*1.3);c.left=c.bottom=-e;c.right=c.top=e;c.far=Math.max(200,rad*6);sun.position.set(center.x+e*.75,center.y+e*1.5,center.z-e);sun.target.position.copy(center);scene.add(sun.target);c.updateProjectionMatrix();}
g.Staszek={build,stage,bounds,fit};
})(window);
