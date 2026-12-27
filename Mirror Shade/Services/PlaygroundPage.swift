import Foundation

enum PlaygroundPage {
    static func html(_ data: Data) -> String {
        """
        <!doctype html><meta charset="utf-8">
        <meta name="viewport" content="width=device-width,initial-scale=1">
        <title>Mirror Shade</title>
        <style>
        body{margin:0;background:#090913;display:grid;place-items:center;height:100dvh}
        main{position:relative;width:min(100vw,112.5dvh);aspect-ratio:9/8;background:#222230;touch-action:none}
        canvas{width:100%;display:block}
        button{position:absolute;transform:translate(-50%,-50%);border:none;border-radius:99px;
        height:17.5%;width:15.556%;background:transparent;padding:0;user-select:none}
        #move{width:31.111%;background:#ffffff24}
        span{display:grid;place-items:center;margin:auto;height:93%;aspect-ratio:1;border-radius:50%;
        background:#b59aff center/contain no-repeat;font:bold min(6vw,6vh) system-ui;color:#100d20}
        </style>
        <main><canvas width="720" height="480"></canvas>
        <button id="move" aria-label="↔"><span></span></button>
        <button id="jump" aria-label="↑"><span>↑</span></button>
        <button id="attack" aria-label="⚡"><span>⚡</span></button></main>
        <script>
        const game=JSON.parse(new TextDecoder().decode(Uint8Array.from(atob('\(data.base64EncodedString())'),c=>c.charCodeAt(0))));
        const ctx=document.querySelector('canvas').getContext('2d'), clips=game.animations;
        const [w,h]=game.size, keys=new Set(), clamp=(n,a,b)=>Math.max(a,Math.min(n,b));
        let x=110,y=58,v=0,ground=true,face=1,stick=0,cool=0,hit=false,spark=0,time=0,last='',prev=0;
        for(const f of Object.values(game.frames)){
            f.image=new Image();
            f.image.src='data:image/png;base64,'+f.png;
        }
        function action(id){
            if(id==='jump' && ground){v=590;ground=false}
            if(id==='attack' && cool<=0){cool=.5;hit=false}
        }
        for(const b of document.querySelectorAll('button')){
            const [px,py]=game.layout.positions[b.id], icon=b.firstElementChild, skin=game.layout.images[b.id];
            b.style.left=px/7.2+'%'; b.style.top=py/6.4+'%';
            if(skin){
                icon.textContent='';
                icon.style.backgroundColor='transparent';
                icon.style.borderRadius=0;
                icon.style.backgroundImage='url(data:image/png;base64,'+skin+')';
            }
            if(b.id!=='move'){b.onclick=()=>action(b.id);continue}
            function drag(e){
                const r=b.getBoundingClientRect();
                stick=clamp(4*((e.clientX-r.left)/r.width-.5),-1,1);
                icon.style.transform='translateX('+(54*stick)+'%)';
            }
            b.onpointerdown=e=>{b.setPointerCapture(e.pointerId);drag(e)};
            b.onpointermove=e=>{if(b.hasPointerCapture(e.pointerId))drag(e)};
            b.onlostpointercapture=()=>{stick=0;icon.style.transform=''};
        }
        onkeydown=e=>{
            keys.add(e.code);
            if(e.code==='ArrowUp'||e.code==='Space'){e.preventDefault();action('jump')}
            if(e.code==='KeyX')action('attack');
        };
        onkeyup=e=>keys.delete(e.code);
        onblur=()=>{keys.clear();stick=0};
        function circle(x,y,r,color){
            ctx.fillStyle=color;ctx.beginPath();ctx.arc(x,y,r,0,Math.PI*2);ctx.fill();
        }
        function tick(now){
            const dt=clamp((now-prev)/1000,0,.05);
            prev=now;cool=Math.max(0,cool-dt);spark=Math.max(0,spark-dt);
            const d=stick || Number(keys.has('ArrowRight'))-Number(keys.has('ArrowLeft'));
            if(Math.abs(d)>.05)face=Math.sign(d);
            x=clamp(x+d*245*dt,35,685);
            const old=y;
            v-=1050*dt;y+=v*dt;ground=false;
            ctx.fillStyle='#110e29';ctx.fillRect(0,0,720,480);
            for(let i=0;i<72;i++)circle(i*191%720,390-i*137%386,(i%3+1)*.6,'#ffffff77');
            for(const [[a,b],[width,height]] of game.platforms){
                const top=b+height;
                ctx.fillStyle='#362e64';ctx.fillRect(a,480-top,width,height);
                if(v<=0&&old>=top&&y<=top&&x>=a&&x<=a+width){v=0;y=top;ground=true}
            }
            const key=cool?'Attack':!ground?'Jump':Math.abs(d)>.7?'Run':Math.abs(d)>.05?'Walk':'Idle';
            const ids=clips[key]||(key==='Run'&&clips.Walk)||clips.default;
            time=last===key?time+dt:0;last=key;
            const f=game.frames[ids[Math.floor(time*Math.max(1,game.frames[ids[0]].fps))%ids.length]];
            ctx.save();ctx.translate(x,480-y);
            ctx.rotate(.18*clamp(Math.min((.5-cool)/.09,(cool-.24)/.17),0,1));
            ctx.scale(face,1);
            if(f.image.naturalWidth)ctx.drawImage(f.image,-w/2,-h,w,h);
            const p=new DOMPoint(590,396).matrixTransform(ctx.getTransform().inverse());
            let custom=false,overlap=false;
            for(const box of f.boxes){
                const [[u,t],[bw,bh]]=box.rect, left=(u-.5)*w, top=(t-1)*h;
                if(game.showBoxes){
                    ctx.strokeStyle=box.role==='body'?'cyan':'red';ctx.lineWidth=2;
                    ctx.strokeRect(left,top,bw*w,bh*h);
                }
                if(box.role==='attack'){
                    custom=true;
                    overlap ||= p.x>=left-24&&p.x<=left+bw*w+24&&p.y>=top-24&&p.y<=top+bh*h+24;
                }
            }
            ctx.restore();
            if(cool&&!hit&&(custom?overlap:p.x>=0&&p.x<=110&&p.y<=0&&p.y>=-120)){hit=true;spark=.35}
            circle(590,396,24-12*spark/.35,'#ff2d55');
            if(spark)for(let i=0;i<12;i++){
                const r=70-200*spark,a=i*Math.PI/6;
                circle(590+r*Math.cos(a),396+r*Math.sin(a),3,'yellow');
            }
            requestAnimationFrame(tick);
        }
        requestAnimationFrame(tick);
        </script>
        """
    }
}
