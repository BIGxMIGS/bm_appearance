'use strict';
const BM=(()=>{
    let caps={},zone='',draftKey='',restoreDraft=null;
    const panel=$('bmPanel'), content=$('bmContent'), money=n=>'$'+Number(n).toLocaleString('en-US');
    const shop=()=>rules?.retail;
    const line=text=>content.append(span('bmLine',text));
    function button(text,fn){
        const b=document.createElement('button');
        b.type='button';b.textContent=text;
        b.onclick=async()=>{
            if(busy||panel.dataset.wait)return;
            panel.dataset.wait='1';
            try{await fn()}catch(err){line(err.message)}finally{delete panel.dataset.wait}
        };
        content.append(b);
    }
    function page(title){
        $('bmTitle').textContent=title;content.replaceChildren();
        if(!panel.open)panel.showModal();
    }
    $('bmClose').onclick=()=>{if(!panel.dataset.wait)panel.close()};
    panel.addEventListener('keydown',e=>e.stopPropagation());
    function clear(){
        if(!draftKey)return;
        try{localStorage.removeItem(draftKey)}catch{}
        restoreDraft=null;
    }
    function draft(){
        if(!draftKey||!previewed||comparison||locked()||pedMenuId||restoreDraft)return;
        try{localStorage.setItem(draftKey,JSON.stringify({...snapshot(),ts:Date.now()}))}
        catch{outfitStatus('Draft storage unavailable','failed')}
    }
    function reset(){
        basket.clear();colourChoice.clear();panel.close();resetOrbit();zone='';restoreDraft=null;
        const row=rows.get(editing);
        draftKey=pedMenuId?'':['bm03',options.serverName,rules.draftScope,editing,row?.citizen_id||'new'].join('.');
        if(!draftKey)return;
        try{
            const d=JSON.parse(localStorage.getItem(draftKey));
            if(d&&Date.now()-d.ts<7*86400000&&model(d.id)&&Array.isArray(d.body)&&d.body.length===37)restoreDraft=d;
        }catch{}
    }
    function apply(d,clothesOnly=false){
        if(!clothesOnly&&!selectableModel(model(d.id)||{})){line('Model is disabled or no longer available.');return}
        if(!model(d.id)||locked()||comparison||busy)return;
        if(clothesOnly&&targetPreset!==d.id){line('Select the same model first.');return}
        const restored=clothesOnly?{...snapshot(),wear:d.wear,styles:d.styles}:d;
        panel.close();
        run(async()=>{
            if(await changeLook(d.id,{...d.wear},true,restored.body||bodyOf(),null,restored)){
                restoreDraft=null;draft();bar();
            }
        });
    }
    const tattooArea=id=>shop()?.zones?.[id]||caps.zones?.[id]||'Unclassified';
    const finish=id=>shop()?.inkFinish?.[id]||caps.inkFinish?.[id]||'';
    const inArea=i=>!shop()?.ink||!zone||tattooArea(i.id)===zone;
    const areas=['','Head & Neck','Torso','Back','Left Arm','Right Arm','Front Legs','Left Leg','Right Leg','Back Legs','Back Left Leg','Back Right Leg','Unclassified'];
    function areaIcon(name){
        const svg=symbol('Body');
        const outline=svg.firstChild;
        outline.setAttribute('d','M14.3 3.2a2.3 2.3 0 1 1-4.6 0 2.3 2.3 0 1 1 4.6 0ZM9 7H7L4 14M15 7h2l3 7M9 7h6l-.5 6 1 9m-7 0 1-9L9 7M9.5 13h5');
        if(!name)return svg;
        const path=outline.cloneNode();
        outline.setAttribute('opacity','.55');
        const left=name.includes('Left'),right=name.includes('Right'),back=name.includes('Back');
        path.setAttribute('d',name==='Head & Neck'?'M14 3a2 2 0 1 1-4 0 2 2 0 1 1 4 0':
            name==='Torso'?'M10 8h4l-2 4Z':name==='Back'?'M10 8l2 2 2-2M12 10v3':
            name.includes('Arm')?(left?'M17 7l3 7':'M7 7l-3 7'):
            name.includes('Leg')?(left||right?((left!==back)?'M14.5 14l1 8':'M9.5 14l-1 8'):'M9.5 14l-1 8m6-8 1 8'):
            'M11 8q2-2 2 0l-1 2m0 2v.1');
        path.setAttribute('stroke-width','2.7');path.style.stroke='var(--bm-accent)';
        svg.append(path);return svg;
    }
    function areaButtons(choices){
        const counts=new Map();
        for(const i of choices){const k=tattooArea(i.id);counts.set(k,(counts.get(k)||0)+1)}
        return areas.filter(k=>!k||counts.has(k)).map(k=>{
            const label=k||'All areas';
            const b=control(label,k===zone,()=>{
                zone=k;page=0;lastSearch=undefined;
                $('filter').value='';$('stylePick').value='';$('presetGrid').scrollTop=0;
                renderStudio();
                const view=/Head/.test(k)?'face':/Arm/.test(k)?'arms':/Leg/.test(k)?'legs':k?'upper':'body';
                angle=/Back/.test(k)?180:/Left/.test(k)?90:/Right/.test(k)?270:0;
                frame=view;markFrame();void scene('camera',{frame,angle});
            });
            b.replaceChildren(areaIcon(k),span('categoryLabel',label));
            b.dataset.category=label;
            b.title=label+' · '+(k?counts.get(k):choices.length);
            return b;
        });
    }
    function appliedTattoos(){
        const list=$('layers'),scroll=list.scrollTop;
        const selected=values(wear).map(piece).filter(i=>i?.group==='Tattoos');
        const disabled=!!comparison||!previewed;
        $('layerCount').textContent=selected.length;
        $('unmapped').hidden=true;
        list.inert=false;
        list.replaceChildren(...selected.map(item=>{
            const line=document.createElement('div'),text=span('layerText','');
            line.className='layerRow';
            const description=[tattooArea(item.id),finish(item.id)].filter(Boolean).join(' · ');
            text.append(span('layerKind',item.label),span('layerName',description));
            text.title=item.label+' · '+description;
            const remove=control('×',false,()=>{if(wear[item.slot]===item.id)tryItem(item)});
            remove.disabled=disabled;remove.title='Remove '+item.label;
            remove.setAttribute('aria-label',remove.title);
            line.append(text,remove);return line;
        }));
        if(!selected.length)list.append(span('inkEmpty','No tattoos applied'));
        list.scrollTop=scroll;
        $('clearLayers').disabled=disabled||!selected.length;
        $('clearLayers').onclick=()=>run(()=>{
            const next={...wear};
            for(const i of selected)delete next[i.slot];
            return changeLook(targetPreset,next);
        });
    }

    function show(item){
        const r=shop();
        if(!r?.ink&&item.group==='Tattoos'&&zone&&caps.zones?.[item.id]!==zone)return false;
        if(!r)return true;
        return r.room?!!r.owned[item.id]||values(rows.get(editing)?.wear).includes(item.id):!!r.prices[item.id];
    }
    function tab(k){
        const r=shop();
        return !r||(r.ink?k==='Details':r.salon?k==='Hair & style':r.room?['Clothing','Accessories','Outfits'].includes(k):
            ['Clothing','Accessories'].includes(k));
    }
    function initial(){
        return shop().ink?'Details':shop().salon?'Hair & style':catalogue.some(i=>show(i)&&sections.Clothing.includes(i.group)&&(!i.sex||i.sex===outfitSex()))?'Clothing':'Accessories';
    }
    const basket=new Set(), colourChoice=new Map();
    const forSale=i=>!!(retailOpen()&&i&&shop().prices[i.id]&&!shop().owned[i.id]&&rows.get(editing)?.wear?.[i.slot]!==i.id);
    const unpaid=()=>Object.entries(wear).some(([slot,id])=>forSale(piece(id)));
    const cartPath='M2 3h3l3 13h11l3-9H6 M10 20a1 1 0 1 1-2 0 1 1 0 1 1 2 0 M20 20a1 1 0 1 1-2 0 1 1 0 1 1 2 0';
    function cardButton(card,item){
        if(!forSale(item))return;
        const btn=control('',false,()=>{
            if(comparison||!forSale(item)||panel.dataset.wait)return;
            if(!basket.delete(item.id)){
                if(basket.size>=128){$('previewStatus').textContent='Checkout before adding more items.';return}
                basket.add(item.id);
            }
            paint();bar();
        });
        btn.className='basketToggle';
        function paint(){
            const added=basket.has(item.id);
            const icon=symbol('Details');
            icon.firstChild.setAttribute('d',cartPath);
            const badge=symbol('Details');
            badge.classList.add('basketAction');
            badge.firstChild.setAttribute('d',added?'M6 6L18 18M18 6L6 18':'M12 4V20M4 12H20');
            btn.replaceChildren(icon,badge);
            btn.setAttribute('aria-pressed',String(added));
            btn.title=(added?'Remove from basket · ':'Add to basket · ')+item.label+' · '+money(shop().prices[item.id]);
            btn.setAttribute('aria-label',btn.title);
            btn.disabled=!!comparison;
        }
        paint();card.append(btn);
    }
    function representative(items){
        const selected=items.find(i=>wear[i.slot]===i.id);
        if(!retailOpen())return selected||items[0];
        const key=textureKey(items[0]);
        if(selected)colourChoice.set(key,selected.id);
        return selected||items.find(i=>i.id===colourChoice.get(key))||items[0];
    }
    function wearStyle(item){
        const line=$('wearStyleLine');
        line.hidden=!retailOpen()||shop().ink;
        if(line.hidden)return;
        const supported=item&&shop()?.shirtStyles?.[item.id]&&item.group==='Shirts';
        const out=$('wearStyleIndex');
        for(const id of ['wearPrev','wearNext']){
            $(id).disabled=true;
            $(id).onclick=null;
        }
        out.textContent=item?'N/A':'—';
        line.title=item?'No alternate wear styles available for this piece.':'Try on a piece first.';
        if(!supported)return;
        const key='s1B3E549C'+item.id;
        const current=nativeStyles?.[key]||'44E21C90';
        const variants=['44E21C90','D0E9DCBF','F656C40F'];
        const pos=variants.indexOf(current==='00000000'?'44E21C90':current);
        line.title='Change how this shirt is worn. The texture stays the same.';
        out.textContent=pos<0?'Custom':['Default','Style 1','Style 2'][pos];
        for(const [name,delta] of [['wearPrev',-1],['wearNext',1]]){
            const button=$(name);
            button.disabled=!!comparison||!previewed;
            button.onclick=()=>run(async()=>{
                if(comparison||wear[item.slot]!==item.id)return;
                const variant=variants[(Math.max(0,pos)+delta+variants.length)%variants.length];
                const look=snapshot();
                look.styles={...look.styles,[key]:variant};
                const ok=await changeLook(targetPreset,look.wear,true,body,null,look);
                if(!ok||!(nativeStyles?.[key]===variant||(variant===variants[0]&&nativeStyles?.[key]==='00000000'))){
                    $('previewStatus').textContent=$('previewStatus').textContent||'This wear style could not be verified on this shirt.';
                }
            });
        }
    }

    const retailOpen=()=>shop()&&!shop().room;
    function bar(){
        const r=shop(), selling=retailOpen(), toolsButton=$('bmTools');
        $('bmOrbitRow').hidden=!selling;
        toolsButton.hidden=!!selling;
        toolsButton.textContent=r?(r.room?'Wardrobe':'Shop'):(restoreDraft?'Recover':'Studio');
        $('sections').querySelectorAll('.bmCartLink,.bmDivider').forEach(el=>el.remove());
        $('saveCharacter').title='';
        if(!r)return;
        $('editorTitle').textContent=r.title;
        $('look').textContent='Test cash '+money(r.balance)+(zone?'  /  '+zone:'');
        if(!selling)return;
        $('saveCharacter').textContent='Finish';
        const ids=[...basket];
        $('saveCharacter').disabled=!previewed||!!comparison||unpaid();
        $('saveCharacter').title=unpaid()?'Buy or take off the unpaid preview first':'Equip this look';
        const link=control('Cart',false,()=>cart());
        link.className='bmCartLink';
        const icon=symbol('Details');
        icon.firstChild.setAttribute('d',cartPath);
        link.prepend(icon);
        link.setAttribute('aria-label','Cart, '+ids.length+' items');
        link.disabled=!!comparison||!previewed;
        if(ids.length)link.append(span('bmQty',String(ids.length)));
        $('sections').append(span('bmDivider',''),link);
    }
    function cart(message=''){
        if(!retailOpen()||comparison||!previewed)return;
        const r=shop(), ids=[...basket], total=ids.reduce((n,id)=>n+r.prices[id],0);
        panel.classList.add('bmCheckout');
        page('Shopping cart');
        const list=document.createElement('div');
        list.className='bmItems';
        const submit=(b,fn)=>{
            b.onclick=async()=>{
                if(busy||panel.dataset.wait||r!==shop())return;
                panel.dataset.wait='1';
                try{await fn()}catch(err){if(panel.open&&r===shop())cart(err.message)}
                finally{delete panel.dataset.wait}
            };
        };
        for(const id of ids){
            const item=piece(id), row=document.createElement('div'), details=document.createElement('div');
            row.className='bmCartRow';
            details.append(span('bmType',item.group==='Tattoos'?[tattooArea(id),finish(id)].filter(Boolean).join(' · '):item.group),span('bmName',item.label));
            const remove=document.createElement('button');
            remove.type='button';remove.textContent='×';remove.setAttribute('aria-label','Remove '+item.label);
            submit(remove,async()=>{
                basket.delete(id);
                renderStudio();cart();
            });
            row.append(details,span('bmPrice',money(r.prices[id])),remove);
            list.append(row);
        }
        if(!ids.length)list.append(span('bmLine',message?'Your cart is empty.':'Use the cart + icon on an item to add it here.'));
        const foot=document.createElement('footer'), buy=document.createElement('button');
        const summary=document.createElement('div');
        summary.append(span('','Total'),span('bmPrice',money(total)));
        foot.append(summary,span('bmLine','Test cash available  '+money(r.balance)));
        const note=span('bmNote',message||(total>r.balance?'Insufficient test cash.':''));
        note.setAttribute('role','status');
        buy.type='button';buy.textContent='Buy · '+money(total);buy.disabled=!ids.length||total>r.balance;
        submit(buy,async()=>{
            const res=await request('bmBuy',{menu:pedMenuId,slot:editing,items:ids});
            if(r!==shop())return;
            if(!res.ok)throw Error(res.error||'Purchase could not be confirmed.');
            r.balance=res.balance;
            for(const id of ids){r.owned[id]=true;basket.delete(id)}
            renderStudio();
            if(panel.open)cart('Purchased for '+money(res.charged)+'. '+(unpaid()?'Buy or take off the unpaid preview before finishing.':'Finish equips your current preview.'));
        });
        foot.append(note,buy);
        content.append(list,foot);
    }
    panel.addEventListener('cancel',e=>{if(panel.dataset.wait)e.preventDefault()});
    panel.addEventListener('close',()=>panel.classList.remove('bmCheckout'));
    const orbit=$('bmOrbit');
    bindRange(orbit.closest('label'),orbit);
    let orbitTick=0;
    function resetOrbit(){
        cancelAnimationFrame(orbitTick);orbitTick=0;
        orbit.value=0;orbit.refreshFill();$('bmDegrees').textContent='0°';
    }
    orbit.oninput=()=>{
        if(!retailOpen())return;
        $('bmDegrees').textContent=orbit.value+'°';
        if(!orbitTick)orbitTick=requestAnimationFrame(()=>{
            orbitTick=0;
            if(!retailOpen()||$('editor').hidden)return;
            angle=0;
            void scene('camera',{orbit:Number(orbit.value),angle:0});
        });
    };
    $('homeCamera').addEventListener('click',resetOrbit);


    function caption(item,label){
        const r=shop(), z=item.group==='Tattoos'?[tattooArea(item.id),finish(item.id)].filter(Boolean).join(' · '):'';
        return [r?.prices[item.id]?(r.owned[item.id]?'Owned':money(r.prices[item.id])):'',z||label].filter(Boolean).join(' · ');
    }
    async function sets(name,remove){
        const res=await request('bmSet',{menu:pedMenuId,slot:editing,name,remove});
        if(!res.ok)throw Error(res.error);
        shop().sets=res.sets;tools();
    }
    function tools(){
        const r=shop();
        page(r?.title||'Character studio');
        if(r?.room){
            line('Test cash '+money(r.balance)+' · Purchases remain owned if you cancel the preview.');
            if(r.room){
                line('Finish to commit a change before saving a named outfit.');
                const input=document.createElement('input');input.maxLength=36;input.placeholder='Outfit name';content.append(input);
                button('Save currently committed outfit',()=>sets(input.value.trim(),false));
                for(const d of values(r.sets)){
                    button('Wear · '+d.name,()=>apply(d,true));
                    button('Delete · '+d.name,()=>sets(d.name,true));
                }
            }
        }
        if(!r&&!pedMenuId&&!locked()){
            if(restoreDraft){
                line('Unsaved appearance from '+new Date(restoreDraft.ts).toLocaleString());
                button('Preview recovered draft',()=>apply(restoreDraft));
                button('Discard draft',()=>{clear();bar();tools()});
            }
            if(rows.get(editing))button('Appearance history',async()=>{
                const result=await request('bmHistory',{slot:editing});
                if(!result.ok)throw Error(result.error);
                page('Previous appearances');
                line('Select a revision to preview it. Use Finish to confirm. Check the face before saving.');
                for(const d of values(result.history))button('Revision '+d.revision+' · '+new Date(d.time*1000).toLocaleString(),()=>apply(d));
            });
        }
        if(!r&&!locked()){
            line('Tattoo area');
            for(const k of ['',...Array.from(new Set(values(caps.zones))).sort()])button(k||'All areas',()=>{
                zone=k;panel.close();selectSection('Details');group='Tattoos';renderStudio();
            });
        }
        if(options.debug)button('Client capabilities',()=>{
            page('Client capabilities');
            for(const [k,v] of Object.entries(caps.functions||{}))line((v?'Available   ':'Missing   ')+k);
            line('NPC face variants · '+(caps.functions?.JdmLookReport?'inspection via Part IDs only':'reader unavailable'));
            line('Skin tone · independent application unavailable');
            line('Function presence does not verify exact face restoration. This build never writes unverified appearance references.');
        });
    }
    $('bmTools').onclick=()=>{if(!busy)tools()};
    async function focus(i){
        const z=i.group==='Tattoos'?tattooArea(i.id):'';
        const view=z?(/Leg/.test(z)?'legs':/Head/.test(z)?'face':/Arm/.test(z)?'arms':'upper'):
            ['Watches','Bracelets','Rings','Gloves','Nails'].includes(i.group)?'hands':cameraFor(i.group);
        angle=/Back/.test(z)||i.group==='Bags'?180:/Left/.test(z)?90:/Right/.test(z)?270:0;
        await scene('camera',{angle,frame:view});
        frame=view;markFrame();
    }
    function warning(next){
        for(const id of values(next)){
            const report=caps.reviews?.[id];
            if(report&&values(next).includes(report.with))
                return report.status==='reported'?'Check torso and arms. This combination has a reported fit issue.':'Check the fit of this untested colour combination.';
        }
        return '';
    }
    function compatible(next){
        for(const [a,b] of values(caps.conflicts))if(values(next).includes(a)&&values(next).includes(b)){
            $('previewStatus').textContent='Incompatible items. Remove '+(piece(a)?.label||a)+' or '+(piece(b)?.label||b);return false;
        }
        return true;
    }
    return {finish,inArea,areaButtons,appliedTattoos,warning,cardButton,representative,wearStyle,bar,caption,show,tab,initial,focus,compatible,reset,clear,draft,
        offerDraft(){if(restoreDraft&&!locked())outfitStatus('Draft available · choose Recover')},
        visible:n=>bodyControls?.[n-1]!==false&&!values(caps.hidden?.[model(targetPreset)?.group]).includes(n),
        async init(){try{caps=await post('bmCapabilities',{})}catch{caps={}}}
    };
})();

(()=>{
    const key=document.createElement('div');
    key.id='bmCounter';key.hidden=true;
    key.innerHTML='<kbd>E</kbd><div><strong></strong><small></small></div>';
    const box=document.createElement('aside');
    box.id='bmSurvey';box.hidden=true;
    box.innerHTML='<header><strong>Shop counters</strong><button data-op="close">Close</button></header>'+
        '<small id="bsCount"></small><div id="bsList"></div><strong id="bsName"></strong><small id="bsId"></small>'+
        '<div id="bsButtons"><button data-op="go">Go to selected</button><button data-op="save">Set counter here</button>'+
        '<button data-op="advance">Save & next  ·  Num 6</button><button data-op="skip">Next without saving</button></div>'+
        '<p id="bsInfo" role="status"></p><small>Num 4 · Toggle cursor &nbsp; / &nbsp; Num 6 · Save & next</small>';
    document.body.append(key,box);
    let sites=[],index=1,waiting=false;
    const send=(action,i)=>{if(!waiting)post('bmSurvey',{action,index:i}).catch(()=>{$('bsInfo').textContent='Could not contact game.'})};
    box.onclick=e=>{
        const b=e.target.closest('button');if(!b)return;
        if(b.dataset.id)return send('select',Number(b.dataset.id));
        if(b.dataset.op==='skip')return send('go',index+1);
        send(b.dataset.op,index);
    };
    window.addEventListener('message',({data:d})=>{
        if(!d)return;
        if(d.type==='bmDesk'){
            key.hidden=!d.visible||!box.hidden||!$('app').hidden;
            if(key.hidden)return;
            key.querySelector('strong').textContent=d.title;
            key.querySelector('small').textContent=d.room?'Open wardrobe':d.kind==='salon'?'Style hair':d.kind==='ink'?'Browse tattoos':'Browse shop';
            return;
        }
        if(d.type==='bmSurveyList'){
            sites=values(d.sites);
            $('bsList').replaceChildren(...sites.map((s,n)=>{
                const b=document.createElement('button');b.dataset.id=n+1;
                b.append(span('',String(n+1).padStart(2,'0')+'  '+s.name),span('bsCode',s.id));
                return b;
            }));return;
        }
        if(d.type!=='bmSurvey')return;
        box.hidden=!!d.closed;
        if(d.closed||!sites.length)return;
        key.hidden=true;waiting=!!d.busy;index=d.index;
        const s=sites[index-1],done=d.done||{};
        box.classList.toggle('walking',!d.cursor);
        $('bsName').textContent=s.name+' · '+s.district;
        $('bsId').textContent=s.id;
        $('bsInfo').textContent=d.message;
        $('bsCount').textContent=index+' of '+sites.length+'   /   '+sites.filter(t=>done[t.id]).length+' positioned';
        for(const b of box.querySelectorAll('button')){
            b.disabled=waiting||(b.dataset.op==='skip'&&index===sites.length);
            if(!b.dataset.id)continue;
            const n=Number(b.dataset.id);
            b.classList.toggle('placed',!!done[sites[n-1].id]);
            b.setAttribute('aria-current',String(n===index));
            if(n===index&&d.cursor)b.scrollIntoView({block:'nearest'});
        }
        box.querySelector('[data-op="advance"]').textContent=index===sites.length?'Save last  ·  Num 6':'Save & next  ·  Num 6';
    });
})();
