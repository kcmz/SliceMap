const {chromium}=require('/opt/node22/lib/node_modules/playwright');const fs=require('fs');
const S={f:'fluent-emoji-flat',g:'game-icons',n:'noto',m:'mdi',f6:'fa6-solid',i:'icon-park-solid',t:'twemoji'},D={};
for(const k in S)D[k]=JSON.parse(fs.readFileSync(`node_modules/@iconify-json/${S[k]}/icons.json`));
const L=fs.readFileSync('sec.txt','utf8').trim().split('\n').filter(l=>l[0]!='#').map(l=>l.split(' ')[0]);
(async()=>{const b=await chromium.launch();const p=await b.newPage();fs.mkdirSync('png',{recursive:true});const yok=[];const fsx=JSON.parse(fs.readFileSync('ozel.json'));
for(const key of new Set(L)){const [s,n]=key.split(':');let d=D[s]||{icons:{}};let i;if(s==='s')i={body:fsx[n],width:24,height:24};else if(s==='p'){const f=`node_modules/@carbon/pictograms/svg/${n}.svg`;if(fs.existsSync(f)){i={body:fs.readFileSync(f,'utf8').replace(/<\/?svg[^>]*>/g,'').replace(/<rect[^>]*fill="none"[^>]*>/g,''),width:32,height:32}}}else i=d.icons[n]||(d.aliases&&d.aliases[n]&&d.icons[d.aliases[n].parent]);if(!i){yok.push(key);continue}
const w=i.width||d.width||16,h=i.height||d.height||16;const svg=`<svg xmlns="http://www.w3.org/2000/svg" width="480" height="480" viewBox="${i.left||0} ${i.top||0} ${w} ${h}" color="#000">${i.body}</svg>`;
const u=await p.evaluate(async s=>{const im=new Image();im.src='data:image/svg+xml;charset=utf-8,'+encodeURIComponent(s);await im.decode();const c=document.createElement('canvas');c.width=c.height=480;c.getContext('2d').drawImage(im,0,0);return c.toDataURL()},svg);
fs.writeFileSync('png/'+key.replace(':','_')+'.png',Buffer.from(u.split(',')[1],'base64'))}
console.log('YOK',yok.join(' '));await b.close()})();
