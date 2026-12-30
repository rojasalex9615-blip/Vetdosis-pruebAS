// Responsive preview carousel. Automatic slides pause for manual interaction,
 // reduced motion and background tabs. No content or auth changes.
(()=>{
 const el=document.querySelector('[data-carousel]');
 if(!el)return;
 const slides=[...el.querySelectorAll('.vd-slide')],dots=[...el.querySelectorAll('[data-slide]')];
 const toggle=el.querySelector('[data-toggle]'),stage=el.querySelector('.vd-stage');
 const reduced=matchMedia('(prefers-reduced-motion: reduce)');
 let index=0,paused=reduced.matches,timer;
 function select(i){
  index=(i+slides.length)%slides.length;
  slides.forEach((s,j)=>{s.classList.toggle('active',index===j);s.setAttribute('aria-hidden',String(index!==j))});
  dots.forEach((d,j)=>d.setAttribute('aria-pressed',String(j===index)));
 }
 function schedule(){
  clearInterval(timer);
  if(!paused&&!document.hidden)timer=setInterval(()=>select(index+1),7000);
  toggle.textContent=paused?el.dataset.play:el.dataset.pause;
  toggle.setAttribute('aria-pressed',String(paused));
  stage.setAttribute('aria-live',paused?'polite':'off');
 }
 function manual(i){paused=true;select(i);schedule()}
 dots.forEach((d,i)=>d.addEventListener('click',()=>manual(i)));
 el.querySelector('[data-carousel-prev]')?.addEventListener('click',()=>manual(index-1));
 el.querySelector('[data-carousel-next]')?.addEventListener('click',()=>manual(index+1));
 toggle.addEventListener('click',()=>{paused=!paused;schedule()});
 el.addEventListener('focusin',e=>{if(!paused&&e.target!==toggle){paused=true;schedule()}});
 // A swipe on the visual, not the controls; vertical page scroll remains native.
 let start=null;
 stage.addEventListener('pointerdown',e=>{if(e.pointerType==='touch' || e.pointerType==='pen')start={x:e.clientX,y:e.clientY}});
 stage.addEventListener('pointercancel',()=>{start=null});
 stage.addEventListener('pointerup',e=>{
  if(!start)return;
  const dx=e.clientX-start.x,dy=e.clientY-start.y;
  start=null;
  if(Math.abs(dx)>50&&Math.abs(dx)>Math.abs(dy)*1.5)manual(index+(dx<0?1:-1));
 });
 document.addEventListener('visibilitychange',schedule);
 reduced.addEventListener('change',()=>{paused=reduced.matches;schedule()});
 select(0);schedule()
})();
(()=>{const frame=document.querySelector('[data-paw-frame]');if(!frame)return;const buttons=[...frame.querySelectorAll('[data-paw-theme]')];buttons.forEach(b=>b.addEventListener('click',()=>{frame.toggleAttribute('data-dark',b.dataset.pawTheme==='dark');buttons.forEach(x=>x.setAttribute('aria-pressed',String(x===b)))}))})();
(()=>{const f=document.querySelector('[data-paw-frame]');if(!f)return;const bs=[...f.querySelectorAll('[data-layout]')];bs.forEach(b=>b.addEventListener('click',()=>{f.dataset.pawLayout=b.dataset.layout;bs.forEach(x=>x.setAttribute('aria-pressed',String(x===b)))}))})();
(()=>{const f=document.querySelector('[data-paw-frame]');if(!f)return;const bs=[...f.querySelectorAll('[data-intensity]')];bs.forEach(b=>b.addEventListener('click',()=>{f.dataset.contrast=b.dataset.intensity;bs.forEach(x=>x.setAttribute('aria-pressed',String(x===b)))}))})();