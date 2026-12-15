import json,glob,os,shutil,re
R=os.environ.get('STASZEK_ROOT',os.path.dirname(os.path.dirname(os.path.abspath(__file__))));G=R+'/gallery'
ASSETS=[('influencer','Figurki influencerów','Jeden generator robi wszystkich ~50 influencerów z ich koloru, czapki, tagów i rzadkości. Na próbkach widać skok od Common do Godly.'),
('crate','Skrzynki','Wszystkie 12 skrzynek z jednego generatora: od kartonu do Viral. Wieko jest osobnym kawałkiem pod animację otwierania.'),
('hatchback','Vlog Hatchback','Pierwsze kupowane auto. Koła stoją dokładnie tam, gdzie fizyka w grze.'),
('island','Wyspy w chmurach','Kawałki nowej mapy skyblock: biomy i mosty.'),
('arena','Arena PvP','Arena do walk influencerami.')]
data=[]
RT=json.load(open(R+'/ratings.json'))
for key,title,desc in ASSETS:
  vs=[]
  for vd in sorted(glob.glob(f'{R}/variants/{key}/*/')):
    L=vd.rstrip('/').split('/')[-1]
    js=sorted(glob.glob(vd+'*.json'))
    if not js or not os.path.exists(vd+'notes.md'):continue
    lines=[l.strip() for l in open(vd+'notes.md') if l.strip()]
    name=lines[0].strip('# *');pitch=next((l for l in lines[1:] if not re.match(r'(?i)(part|części)',l)),'')
    samples=[]
    for j in js:
      s=json.load(open(j));sid=s['id'];base=f'{key}_{L}_{sid}'
      if not os.path.exists(f'{G}/img/{base}.jpg'):continue
      shutil.copy(j,f'{G}/specs/{base}.json')
      samples.append({'id':sid,'title':s.get('title',sid),'img':f'img/{base}.jpg','spec':f'specs/{base}.json','parts':len(s['parts'])})
    vs.append({'rated':RT.get(f'{key}-{L}',''),'key':f'{key}-{L}','letter':L,'name':name,'pitch':pitch,'samples':samples})
  if vs:data.append({'key':key,'title':title,'desc':desc,'variants':vs})
json.dump(data,open(G+'/data.json','w'),ensure_ascii=False)
print(sum(len(a['variants']) for a in data),'variants')
