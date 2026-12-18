'use strict';

const $ = id => document.getElementById(id);
const form = $('characterForm');
let rows = new Map();
let active;
let selected;
let editing;
let presets = [];
let spawns = [];
let wardrobeUnavailable, preserveWear, hairProfile, nativeStyles;
let previewed;
let targetPreset;
let catalogue, rules;
let wear = {}, category, group, frame;
// VI-MP #184 control order, Lua indices 1..36 plus size at 37.
const regions = {
    Build:[37,12,13,16,17,29,30,35,36],
    Chest:[1,2,3,4,5,6,7,8],
    Torso:[9,10,11,14,15,33,34],
    Arms:[25,26,27,28,31,32],
    Legs:[18,19,20,21,22,23,24]
};
const measures = [
    'Chest fat','Chest muscle','Breast size','Breast height','Breast spacing','Breast roundness','Cleavage','Chest height',
    'Belly fat','Belly muscle','Belly roundness','Waist fullness','Waist muscle','Hip fat','Hip muscle','Hip width','Hip height',
    'Glute fat','Glute muscle','Glute size','Thigh fat','Thigh muscle','Calf fat','Calf muscle',
    'Shoulder fat','Shoulder muscle','Upper arm fat','Upper arm muscle','Biceps','Triceps','Forearm fat','Forearm muscle',
    'Back fat','Back muscle','Neck fat','Neck muscle','Overall size'
];
const bodyOf = row => Array.isArray(row?.body) ? row.body.slice() : [...Array(36).fill(0),100];
let bodyReady=false, bodyMode, bodyControls, body=bodyOf(), sendingBody, queuedBody;
function updateBody(){
    queuedBody=body.slice();
    if(!sendingBody)sendingBody=(async()=>{
        while(queuedBody){
            const draft=queuedBody;queuedBody=null;
            try {
                const r=await scene('body',{body:draft});
                if(!r.ok)throw Error('Body unavailable for this preview.');
                $('previewStatus').textContent='';
            }catch(e){$('previewStatus').textContent=e.message}
        }
    })().finally(()=>{sendingBody=null});
}
function rememberBody(before){
    if(same(before,snapshot()))return;
    past.push(before);if(past.length>25)past.shift();future=[];
    $('undo').disabled=false;$('redo').disabled=true;
    $('compare').disabled=!originalDraft||same(snapshot(),originalDraft);
}
// During a drag, the original track owns the pointer even outside its row.
let activeRange=null;
function bindRange(row,input){
    function fill(){
        input.style.setProperty('--fill',100*(input.value-input.min)/(input.max-input.min)+'%');
    }
    input.refreshFill=fill;
    fill();
    input.addEventListener('input',fill);
    row.addEventListener('click',e=>e.preventDefault());
    row.addEventListener('pointerdown',e=>{
        if(e.button!==0||!e.isPrimary||input.disabled||busy||activeRange)return;
        e.preventDefault();
        const id=e.pointerId, box=input.getBoundingClientRect();
        const min=Number(input.min),max=Number(input.max);
        const inset=10,width=Math.max(1,box.width-inset*2);
        const start=box.left+inset;
        const knob=start+width*(Number(input.value)-min)/(max-min);
        // Keep the original grab offset near the thumb. Else jump to the press.
        const offset=Math.abs(e.clientX-knob)<=inset?e.clientX-knob:0;
        const events=new AbortController();
        const options={capture:true,signal:events.signal};
        activeRange=row;
        row.classList.add('dragging');
        input.focus({preventScroll:true});
        function move(event){
            if(event.pointerId!==id||!row.isConnected)return;
            const ratio=Math.max(0,Math.min(1,(event.clientX-offset-start)/width));
            const old=input.value;
            input.value=String(min+ratio*(max-min));
            if(input.value!==old)input.dispatchEvent(new Event('input',{bubbles:true}));
        }
        function finish(event){
            if(event.pointerId!==undefined&&event.pointerId!==id)return;
            if(event.type==='pointerup')move(event);
            events.abort();
            if(row.hasPointerCapture(id))row.releasePointerCapture(id);
            activeRange=null;
            row.classList.remove('dragging');
            input.dispatchEvent(new Event('change',{bubbles:true}));
        }
        window.addEventListener('pointermove',move,options);
        window.addEventListener('pointerup',finish,options);
        window.addEventListener('pointercancel',finish,options);
        window.addEventListener('blur',finish,{signal:events.signal});
        row.addEventListener('lostpointercapture',finish,{signal:events.signal});
        // Some embedded browsers dispatch pointer events without capture support.
        try{row.setPointerCapture(id)}catch{}
        move(e);
    });
}
function drawBody(){
    const grid=$('presetGrid');
    if(!Object.hasOwn(regions,group))group='Build';
    $('groups').replaceChildren(...Object.keys(regions).map(name=>{
        const button=control(name,group===name,()=>{
            group=name;grid.scrollTop=0;drawBody();setFrame(cameraFor(name));
        });
        button.replaceChildren(symbol(categoryIcon(name)),span('categoryLabel',name));
        return button;
    }));
    grid.replaceChildren(...regions[group].map(n=>{
        const label=document.createElement('label'),slider=document.createElement('input');
        const output=span('measurement','');
        const show=()=>output.textContent=body[n-1]+(n===37?'%':'');
        slider.type='range';const offsets=bodyMode==='offsets';
        slider.min=n===37?(offsets?95:100):-100;slider.max=n===37?(offsets?115:125):100;
        slider.value=body[n-1];const absent=bodyControls?.[n-1]===false;
        slider.disabled=!!comparison||!previewed||locked()||absent;
        let before;
        slider.oninput=()=>{
            if(busy||locked()||comparison)return;
            before??=snapshot();
            body[n-1]=Number(slider.value);show();updateBody();
        };
        slider.onchange=()=>{if(before)rememberBody(before);before=null};
        show();
        if(absent)output.textContent='Unavailable';
        if(n===37 && Number(slider.value)!==body[n-1])output.textContent=slider.value+'% · saved '+body[n-1]+'%';
        label.append(measures[n-1],output,slider);bindRange(label,slider);return label;
    }));
    $('count').textContent='36 controls + size';
    $('random').textContent='Reset body';
    $('random').disabled=!!comparison||!previewed||locked();
    $('random').onclick=()=>{
        if(busy||comparison||locked())return;
        const before=snapshot();body=bodyOf();rememberBody(before);updateBody();renderStudio();
    };
}
const sections = {
    Appearance: ['Women','Men'],
    Body: [],
    'Hair & style': ['Hair','Hair colour','Facial hair','Beard colour','Brows','Chest hair'],
    Details: ['Makeup','Nails','Tattoos'],
    Clothing: ['Tops','Shirts','Sweatshirts','Hoodies','Jackets','Vests','Trousers','Shorts','Skirts','Leggings','Shoes','Socks'],
    Accessories: ['Hats','Helmets','Masks','Glasses','Headphones','Necklaces','Watches','Bracelets','Rings','Earrings','Gloves','Bags']
};
const values = obj => Object.values(obj || {});
// Both catalogues are replaced together at entry. Avoid scanning thousands
// of rows for each worn item and every texture comparison.
const indices=new WeakMap();
function byId(items,id){
    if(!items)return;
    if(!indices.has(items))indices.set(items,new Map(items.map(item=>[item.id,item])));
    return indices.get(items).get(id);
}
const model=id=>byId(presets,id);
const piece=id=>byId(catalogue,id);
const allowed = item => !item.unavailable && !rules.disabled[item.id] && !rules.disabled[item.group];

let destination;
let readyEntry, pedMenuId;
let busy = false;

function status(message = '') {
    $('status').textContent = message;
}

function setPreviewCover(visible, message = 'Preparing character…') {
    const cover = $('previewCover');
    if (!cover) return;
    $('previewCoverText').textContent = message;
    cover.classList.toggle('is-ready', !visible);
}

function show(view) {
    closePedMenu();
    for (const id of ['loading', 'picker', 'editor', 'spawn']) $(id).hidden = id !== view;
    $('app').classList.toggle('roster',view==='picker');
    if (view !== 'picker') $('app').classList.remove('roster-covering');
    $('app').classList.toggle('studio', view === 'editor');
    $('app').classList.toggle('arriving',view==='spawn');
    $('location').textContent = {editor: 'Character creator', spawn: 'Spawn selection'}[view] || 'Character selection';
}

async function post(path, data) {
    const response = await fetch('https://' + GetParentResourceName() + '/' + path, {
        method: 'POST',
        headers: {'Content-Type': 'application/json'},
        body: JSON.stringify(data)
    });
    if (!response.ok) throw new Error('The character interface could not contact the game.');
    return response.json();
}

function request(action, fields = {}) {
    return post('characterRequest', {action, ...fields});
}

function scene(action, fields = {}) {
    if(action==='preview'||action==='camera')fields={layout:studioLayout(),...fields};
    return post('characterScene', {action, ...fields});
}

async function run(action) {
    if (busy) return;
    endOrbit();
    busy = true;
    $('app').setAttribute('aria-busy', 'true');
    status();
    try {
        if(sendingBody)await sendingBody;
        await action();
    } catch (error) {
        status(error.message);
        if (!$('loading').hidden) $('retry').hidden = false;
    } finally {
        $('app').removeAttribute('aria-busy');
        busy = false;
        if(!$('app').hidden&&!$('editor').hidden&&previewed)refreshLayout();
    }
}

function span(css, text) {
    const element = document.createElement('span');
    if (css) element.className = css;
    if (text) element.textContent = text;
    return element;
}

async function selectSlot(slot) {
    selected = slot;
    for (const card of $('slotGrid').children) card.setAttribute('aria-pressed', String(Number(card.dataset.slot) === slot));
    $('removeSlot').disabled = !rows.has(slot) || rows.get(slot).archived;
    $('continue').disabled = $('removeSlot').disabled;
    $('editAppearance').disabled = $('removeSlot').disabled;
    $('editAppearance').textContent = !rules.editing && rows.get(slot)?.preset ? 'Preview character' : 'Edit appearance';
    const row=rows.get(slot);
    const valid=row&&!row.archived;
    $('citizenLabel').textContent=valid?'CITIZEN ID  /  '+row.citizen_id:'';
    $('characterName').textContent=valid?row.first_name+' '+row.last_name:'';
    $('characterBio').textContent=valid?row.description||'':'';
    $('characterBio').title=$('characterBio').textContent;
    $('app').classList.add('roster-covering');
    if(!valid||!row.preset){
        $('rosterFallback').textContent=valid?'Choose an appearance':rows.size<5?'Choose an empty slot':'No active characters';
        await scene('close');
        return;
    }
    $('rosterFallback').textContent='Loading character…';
    const result=await scene('preview',{preset:row.preset,body:row.body,hair:row.hair,styles:row.styles,wear:row.wear,frame:'body',reposition:true});
    if(result.ok) $('app').classList.remove('roster-covering');
    else {
        $('rosterFallback').textContent='Preview unavailable';
        await scene('close');
    }
    status(result.ok?'':result.error || 'Preview unavailable. You can still edit this character.');
}

async function picker() {
    $('app').classList.add('roster-covering');
    show('picker');
    $('slotCount').textContent = rows.size + ' of 5 slots used';
    $('slotGrid').replaceChildren();
    for (let slot = 1; slot <= 5; slot++) {
        const row = rows.get(slot);
        const card = document.createElement('button');
        card.type = 'button';
        card.className='arrivalCard'+(row?'':' vacant');
        card.dataset.slot=slot;
        card.disabled=Boolean(row?.archived);
        const info=span('arrivalInfo','');
        const name=row?row.first_name+' '+row.last_name:'Create character';
        info.append(span('arrivalName',name));
        if(row){
            const detail=row.archived?'Archived':(slot===active?'Last used · ':'')+'Citizen '+row.citizen_id;
            info.append(span('arrivalDetail',detail));
        }
        const icon=span(row?'arrivalTick':'slotPlus',row?'✓':'+');
        icon.setAttribute('aria-hidden','true');
        card.title=name;
        card.append(span('arrivalNumber',String(slot).padStart(2,'0')),info,icon);
        card.addEventListener('click', () => {
            if (busy) return;
            if (row) run(()=>selectSlot(slot));
            else run(() => openEditor(slot));
        });
        $('slotGrid').append(card);
    }
    await selectSlot(selected);
}

async function loadSlots(preferred, toSpawn = false) {
    show('loading');
    $('retry').hidden = true;
    for (let attempt = 0; attempt < 15; attempt++) {
        const result = await request('open');
        if (result.ok) {
            rows = new Map((Array.isArray(result.rows) ? result.rows : Object.values(result.rows || {})).map(row => [row.slot, row]));
            rules = result.rules;
            active = result.active;
            if (rows.get(active)?.archived) active = undefined;
            selected = preferred ?? active ?? [...rows.values()].find(row=>!row.archived)?.slot;
            if (toSpawn && rows.has(selected)) openSpawn();
            else if (rows.size) await picker();
            else await openEditor(1);
            return;
        }
        if (!result.loading) throw new Error(result.error || 'Could not load your character slots.');
        await new Promise(resolve => setTimeout(resolve, 800));
    }
    throw new Error('Your account is taking longer to load.');
}

function control(label, selected, action) {
    const button = document.createElement('button');
    button.type = 'button';
    button.textContent = label;
    button.setAttribute('aria-pressed',String(selected));
    button.onclick = () => { if (!busy) action(); };
    return button;
}

function listChoices() {
    if (category === 'Appearance') return presets.filter(allowed);
    const sex = model(targetPreset).group === 'Men' ? 1 : 2;
    return catalogue.filter(item => sections[category].includes(item.group) && allowed(item) && (!item.sex || item.sex === sex));
}

const icons = {
    Body:'M9 3h6l1 2 5 2-2 6-3-1 1 9H7l1-9-3 1-2-6 5-2Z',
    Appearance:'M5 21v-2a7 5 0 0 1 14 0v2M8 7a4 5 0 1 0 8 0a4 5 0 1 0-8 0',
    'Hair & style':'M4 19C1 11 4 3 12 3s11 8 8 16M5 12q6-1 9-7q0 5 5 7M7 13q0 6 5 8q5-2 5-8',
    Details:'M12 2l2.5 7.5L22 12l-7.5 2.5L12 22l-2.5-7.5L2 12l7.5-2.5Z',
    Clothing:'M8 3q4 5 8 0l6 3-2 6-3-1v10H7V11l-3 1-2-6Z',
    Accessories:'M2 12h7l2 2h2l2-2h7l-1 5q-5 5-8-2h-2q-3 7-8 2ZM2 12l3-7h2m15 7-3-7h-2',
    bottom:'M6 3h12l2 18h-6l-2-11-2 11H4ZM6 6h12',
    Shoes:'M3 8h5l2 3 3-1 3 3 5 2v4H3ZM3 16h18',
    Hats:'M3 15q0-11 9-11t9 11ZM3 15l-1 3h12l6-3M11 4v10',
    Bags:'M5 9h14l2 12H3ZM9 11V6a3 3 0 0 1 6 0v5',
    Watches:'M8 7V2h8v5m0 10v5H8v-5M6 12a6 6 0 1 0 12 0a6 6 0 1 0-12 0M12 9v3l2 1',
    Headphones:'M3 16V11a9 9 0 0 1 18 0v5M3 12h4v8H3ZM17 12h4v8h-4Z',
    Shirts:'M8 3h8l5 3-1 6-3-1v10H7V11l-3 1-1-6ZM8 3l4 5 4-5M12 8v13M7 4l1 5 4-1 4 1 1-5',
    Sweatshirts:'M8 4q4 4 8 0l4 3 2 12-3 1-2-9v10H7V11l-2 9-3-1L4 7ZM7 18h10',
    Hoodies:'M7 7Q7 2 12 2t5 5l3 2 2 10-4 1-1-7v8H7v-8l-1 7-4-1L4 9ZM7 7l5 3 5-3M10 10v3m4-3v3M9 18l1-3h4l1 3',
    Jackets:'M9 2h6l1 3 4 2 2 13-4 1-2-10v10H8V11L6 21l-4-1L4 7l4-2ZM9 2l3 8 3-8M12 10v11M7 6l1 3 4 2 4-2 1-3',
    Vests:'M6 3h3l3 6 3-6h3q-2 8 2 9v9H4v-9Q8 11 6 3ZM12 9v12M6 15h4m4 0h4',
    Shorts:'M5 4h14l2 15h-7l-2-7-2 7H3ZM5 7h14M5 12l4-5m6 0 4 5',
    Skirts:'M7 4h10l4 15q-9 3-18 0ZM6 8h12M10 9 8 20m6-11 2 11',
    Leggings:'M6 3h12l-1 18h-3l-2-12-2 12H7ZM6 6l6 2 6-2',
    Socks:'M9 3h9v12l-7 6q-6 2-7-3l5-5ZM9 6h9m-4 12q-1-4 4-5',
    Helmets:'M3 15Q1 4 12 3q9 0 9 10l-4 7H9l-2-6ZM3 10h12l-2 4H6m10-3h1',
    Masks:'M4 4q8 3 16 0v8q-2 8-8 9-6-1-8-9ZM7 10l3 1m7-1-3 1m-4 5h4',
    Necklaces:'M3 3q1 11 9 13 8-2 9-13M12 16l3 3-3 3-3-3Z',
    Bracelets:'M3 10a9 5 0 1 0 18 0 9 5 0 1 0-18 0Zm0 0v4a9 5 0 0 0 18 0v-4M8 15v3m8-3v3',
    Rings:'M5 14a7 7 0 1 0 14 0 7 7 0 1 0-14 0ZM8 4l2-2h4l2 2-4 4Z',
    Gloves:'M7 21v-3l-4-6q0-3 3-1l2 2V5a1.4 1.4 0 0 1 3 0v5-7a1.4 1.4 0 0 1 3 0v7-5a1.4 1.4 0 0 1 3 0v6-3q2-2 3 0v6l-3 4v3Z',
    Earrings:'M6 6a2 2 0 1 0 0-4 2 2 0 1 0 0 4Zm0 2q-7 12 0 13Q13 20 6 8ZM18 6a2 2 0 1 0 0-4 2 2 0 1 0 0 4Zm0 2q-7 12 0 13 7-1 0-13Z',
    Looks:'M4 3h16v18l-8-5-8 5Z'
};
const categoryIcon=key=>({Women:'Appearance',Men:'Appearance',Tops:'Clothing',Trousers:'bottom',Glasses:'Accessories',
    Hair:'Hair & style','Hair colour':'Hair & style','Facial hair':'Appearance',Brows:'Appearance',
    Build:'Body',Chest:'Body',Torso:'Clothing',Arms:'Gloves',Legs:'bottom','Chest hair':'Body'})[key]||key;
function symbol(key){
    const el=document.createElementNS('http://www.w3.org/2000/svg','svg');
    el.setAttribute('viewBox','0 0 24 24');
    el.setAttribute('aria-hidden','true');
    const p=document.createElementNS(el.namespaceURI,'path');
    p.setAttribute('d',icons[key] || icons.Details);
    el.append(p);
    return el;
}
const colours={pink:'#f1a4bf',red:'#e57067',blue:'#73a8ee',navy:'#657daa',green:'#92cfa1',white:'#f5f1ea',grey:'#aaaab9',black:'#858592',brown:'#bf8866',gold:'#e5b560',orange:'#f99861',purple:'#b597d6',yellow:'#e5d377',blonde:'#f6dfae'};
let past=[], future=[], originalDraft, comparison;
const snapshot=()=>({id:targetPreset,wear:{...wear},styles:nativeStyles,hair:hairProfile,body:body.slice()});
const locked=()=>$('editor').classList.contains('readonly');
const same=(a,b)=>a.id===b.id && JSON.stringify(a.styles)===JSON.stringify(b.styles) && String(a.body)===String(b.body) && JSON.stringify(a.wear)===JSON.stringify(b.wear);
// Read game layers separately from the player's catalogue selections.
let wearingSerial=0, wearingTimer, wearingFolded=false;
const outerOrder=['Coat','Jacket','Hoodie','Vest','Gilet','Sweatshirt','Shirt','T-shirt','Tank top'];
function updateWearing(){
    const serial=++wearingSerial;
    clearTimeout(wearingTimer);
    const panel=$('wearing');
    panel.hidden=!['Clothing','Accessories'].includes(category)||locked()||!catalogue.length;
    if(panel.hidden)return;
    $('layerBody').hidden=wearingFolded;
    $('foldWearing').textContent=wearingFolded?'+':'−';
    $('foldWearing').setAttribute('aria-expanded',String(!wearingFolded));
    $('layerUndo').disabled=!past.length||!!comparison;
    if(wearingFolded)return;
    $('clearLayers').disabled=true;
    $('layers').inert=true;
    if(!previewed||previewed!==targetPreset){
        $('layerCount').textContent='…';
        $('layers').replaceChildren();
        return;
    }
    const id=targetPreset;
    async function read(){
        if(serial!==wearingSerial||$('editor').hidden||labDialog.open)return;
        try{
            const result=await scene('wearing',{preset:id});
            if(serial!==wearingSerial)return;
            if(!result.ok)throw Error();
            const rows=values(result.layers);
            const rank=row=>outerOrder.includes(row.kind)?outerOrder.indexOf(row.kind):99;
            const known=rows.filter(r=>r.kind).sort((a,b)=>rank(a)-rank(b)||a.kind.localeCompare(b.kind));
            const unknown=rows.filter(r=>!r.kind);
            const removable=known.filter(r=>r.removable);
            $('layerCount').textContent=known.length;
            const list=$('layers'),scroll=list.scrollTop;
            list.replaceChildren(...known.map(row=>{
                const line=document.createElement('div');
                line.className='layerRow';
                const text=span('layerText','');
                text.append(span('layerKind',row.kind),span('layerName',row.label||'Original outfit'));
                text.title=(row.label||row.kind)+' / '+row.id;
                const remove=control('×',false,()=>removeLayers([row]));
                remove.disabled=!!comparison||!row.removable;
                remove.title=remove.disabled?'Protected or unavailable':'Remove '+row.kind;
                remove.setAttribute('aria-label',remove.title);
                line.append(text,remove);
                return line;
            }));
            if(!known.length)list.append(span('layerName',rows.length?'No recognised garments':'Waiting for outfit…'));
            list.inert=false;
            list.scrollTop=scroll;
            $('unmapped').hidden=!unknown.length;
            $('unknownCount').textContent='Unidentified · '+unknown.length+' protected';
            $('unknownList').textContent=unknown.map(r=>r.slot+' / '+r.id).join('\n');
            $('clearLayers').disabled=!removable.length||!!comparison;
            $('clearLayers').onclick=()=>removeLayers(removable);
            if(!rows.length)wearingTimer=setTimeout(read,800);
        }catch{
            if(serial===wearingSerial)$('layers').textContent='Outfit unavailable. Try refresh.';
        }
    }
    wearingTimer=setTimeout(read,100);
    // A newly loaded model can report the previous outfit for one read cycle.
    if(!values(wear).length){
        const initial=wearingTimer;
        setTimeout(()=>{if(serial===wearingSerial&&initial===wearingTimer)read()},1950);
    }
}
function removeLayers(rows){
    if(busy||locked()||comparison||!previewed||!rows.length)return;
    run(async()=>{
        const snapshot=await scene('wearing',{preset:targetPreset});
        if(!snapshot.ok||rows.some(r=>!values(snapshot.layers).some(n=>n.removable&&n.slot===r.slot&&n.id===r.id))){
            updateWearing();
            throw Error('Outfit changed. Check the refreshed layers.');
        }
        const next={...wear};
        for(const row of rows){
            for(const [key,id] of Object.entries(next))if(id===row.id)delete next[key];
            next['off:'+row.slot]='off';
        }
        await changeLook(targetPreset,next);
    });
}
$('foldWearing').onclick=()=>{wearingFolded=!wearingFolded;updateWearing()};
$('layerRefresh').onclick=updateWearing;
$('layerUndo').onclick=()=>$('undo').click();

function positionGroups(){
    const rail=$('categoryRail'), tabs=$('groups');
    const vertical=!locked();
    $('editor').classList.toggle('wardrobeOpen',vertical);
    rail.hidden=!vertical;
    if(vertical){
        if(tabs.parentElement!==rail)rail.append(tabs);
        if(rail.dataset.section!==category){
            rail.dataset.section=category;
            rail.scrollTop=0;
        }
    }else if(tabs.parentElement===rail){
        $('filter').before(tabs);
        delete rail.dataset.section;
    }
}
function renderStudio(){
    positionGroups();
    $('pedFilters').hidden=category!=='Appearance'||locked();
    updateWearing();
    const choices=listChoices(), models=category==='Appearance';
    const groups=sections[category].filter(k=>choices.some(i=>i.group===k));
    if(!groups.includes(group)) group=groups[0];
    if(models){
        const roles=new Set(choices.filter(i=>i.group===group).map(i=>i.kind||'Presets'));
        for(const opt of $('pedKind').options)opt.disabled=!!opt.value&&!roles.has(opt.value);
        if($('pedKind').selectedOptions[0]?.disabled)$('pedKind').value='';
    }
    syncPedFilters();
    $('identityPanel').hidden=!models;
    $('sections').replaceChildren(...Object.keys(sections).filter(key=>key==='Body'?bodyReady:key==='Appearance'||(!wardrobeUnavailable &&
        catalogue.some(i=>allowed(i)&&sections[key].includes(i.group)))).map(key=>{
        const b=control(key==='Hair & style'?'Hair':key==='Appearance'?'Character':key,category===key,()=>selectSection(key));
        b.prepend(symbol(key));return b;
    }));
    const layer=category==='Clothing'&&choices.find(i=>i.group===group)?.layer;
    $('choices').textContent=layer?'Clothing · '+layer+' layer':category;
    const sculpt=category==='Body';
    $('filter').hidden=sculpt;
    $('presetGrid').classList.toggle('sculpt',sculpt);
    $('random').textContent='Shuffle';
    if(sculpt){$('textureLine').hidden=true;$('wardrobeTools').hidden=$('fitBox').hidden=true;$('pages').hidden=true;drawBody()}
    else renderCatalogue(choices,models,groups);
    const current=model(targetPreset);
    $('look').textContent=current.group+' / '+current.label;
    $('equipped').replaceChildren(...values(wear).filter(id=>id!=='off').map(id=>{
        const item=piece(id);return control(item.label+' ×',false,()=>tryItem(item));
    }));
    $('saveCharacter').disabled=!previewed||!!comparison;
    $('saveCharacter').textContent=locked()?'Choose spawn →':'Finish →';
    $('undo').disabled=!past.length||!!comparison;
    $('redo').disabled=!future.length||!!comparison;
    $('compare').disabled=!comparison&&(!originalDraft||same(snapshot(),originalDraft));
    $('compare').textContent=comparison?'Return to edit':'Before';
    $('labOpen').disabled=!previewed||!!comparison||locked();
    $('reset').hidden=!catalogue.length;
    $('reset').disabled=!!comparison;
}
// Personal notes are separate from saved looks and the server's item rules.
const reported=new Set('F11C5D68 6BA65356 967D4685 7DE7F7D9 83380181 9406A31E 0300020B 4F319A6D E6AC4964 84593146 BC6F388F F183CFBF CD1606E4 0DED0891 1FAAAC0C 98A3197B FB25E303'.split(' '));
const extraChecks=new Set('9C36858F 37D61C5A 146DA4E6 61B23F6E D95E4621'.split(' '));
const fitLabels={fits:'Fits',missing:'Missing body',clips:'Clipping',unsure:'Unsure',clear:'Clear'};
let stars={}, reviews={}, reviewBuild='', fitFocus='', labVisible=false;
const fitKey=id=>(model(targetPreset).group==='Men'?1:2)+':'+id+':0';
const family=item=>item.label.split(' · ')[0];
// Approximate colour families from catalogue swatches. Never change the item hash.
const shadeCache=new Map();
function shadeFor(item){
    if(!item.swatch)return 'Unlisted';
    if(shadeCache.has(item.swatch))return shadeCache.get(item.swatch);
    const [r,g,b]=item.swatch.slice(1).match(/../g).map(v=>parseInt(v,16));
    const hi=Math.max(r,g,b),lo=Math.min(r,g,b),d=hi-lo;
    const h=!d?0:((hi===r?(g-b)/d:hi===g?2+(b-r)/d:4+(r-g)/d)+6)%6*60;
    let shade;
    if(hi<46)shade='Black';
    else if(d<22)shade=lo>211?'White':'Grey';
    else if(h<14||h>=345)shade=hi>190&&g>88?'Pink':'Red';
    else if(h<48)shade=hi<170?'Brown':lo>112?'Beige':'Orange';
    else if(h<69)shade='Yellow';
    else if(h<165)shade='Green';
    else if(h<195)shade='Teal';
    else if(h<260)shade='Blue';
    else if(h<320)shade='Purple';
    else shade='Pink';
    shadeCache.set(item.swatch,shade);
    return shade;
}
const ratingOf=id=>reviews[fitKey(id)]?.rating;
function saveNote(data,commit){
    if(busy||locked()||comparison)return;
    run(async()=>{
        const result=await post('wardrobeNotes',data);
        if(!result.ok)throw Error('Could not save your local wardrobe note.');
        commit();
        renderStudio();
    });
}
function fitTools(choices,models,query){
    $('wardrobeTools').hidden=models||locked();
    $('fitBox').hidden=models||locked()||!labVisible;
    if(models)return 'all';
    const show=$('showPick');
    const female=model(targetPreset).group==='Women'&&category==='Clothing';
    for(const option of show.options){
        option.hidden=['reported','extra'].includes(option.value)?!female:!reviewBuild&&option.value!=='all';
        if(option.hidden&&option.selected)show.value='all';
    }
    const style=$('stylePick'), previous=style.value;
    const counts=new Map();
    for(const item of choices)if(item.group===group){
        const name=family(item);
        counts.set(name,(counts.get(name)||0)+1);
    }
    style.replaceChildren(new Option('All styles',''),...[...counts].sort(([a],[b])=>a.localeCompare(b)).map(([name,n])=>new Option(name+' ('+n+')',name)));
    if(counts.has(previous))style.value=previous;
    style.disabled=!!query||!['all','new'].includes(show.value);
    const shade=$('shadePick'),oldShade=shade.value;
    const shades=new Set(choices.filter(i=>style.disabled||i.group===group&&(!style.value||family(i)===style.value)).map(shadeFor));
    shade.replaceChildren(new Option('Colours',''),...[...shades].sort().map(s=>new Option(s,s)));
    if(shades.has(oldShade))shade.value=oldShade;
    $('fitOpen').disabled=!reviewBuild;
    $('fitOpen').setAttribute('aria-pressed',String(labVisible));
    if(!labVisible)return show.value;
    const pick=$('fitPiece'),equipped=values(wear).map(piece).filter(Boolean);
    pick.replaceChildren(...equipped.map(i=>new Option(i.label,i.id)));
    if(equipped.some(i=>i.id===fitFocus))pick.value=fitFocus;
    if(!equipped.length)pick.add(new Option('Choose a piece to review',''));
    const id=pick.value,note=ratingOf(id);
    const progress=choices.filter(i=>ratingOf(i.id)).length+' / '+choices.length+' rated in section';
    $('fitHint').textContent=(id?id+' · '+(fitLabels[note]||'Unrated')+' · ':'')+progress;
    const retry=$('repairTop');
    retry.hidden=!['top','Shirts','Hoodies','outer','Sweatshirts','Vests'].includes(piece(id)?.slot);
    retry.disabled=!!comparison||previewed!==targetPreset;
    if(!retry.hidden)$('fitHint').textContent+=' · Missing arms or torso? Retry before rating.';
    retry.onclick=()=>run(async()=>{
        if(locked()||comparison||previewed!==targetPreset||!values(wear).includes(id))return;
        status('Checking clothing and body layers…');
        const result=await scene('repairTop',{preset:targetPreset,id});
        if(!result.ok)throw Error(result.error||'Could not verify outfit.');
        status('Outfit verified. Check the arms and torso before rating.');
    });
    $('fitVotes').replaceChildren(...Object.entries(fitLabels).map(([vote,label])=>{
        const b=control(label,note===vote,()=>{
            if(!id||previewed!==targetPreset||!values(wear).includes(id))return;
            const preset=targetPreset,key=fitKey(id);
            saveNote({op:'rate',value:vote,preset,id},()=>{
                if(vote==='clear')delete reviews[key];
                else reviews[key]={rating:vote,preset};
            });
        });
        b.disabled=!id||!!comparison||previewed!==targetPreset||(vote==='clear'&&!note);
        return b;
    }));
    return show.value;
}
function showPiece(item,mode){
    const id=item.id;
    switch(mode){
        case 'stars':return !!stars[id];
        case 'reported':return reported.has(id);
        case 'extra':return extraChecks.has(id);
        case 'new':return !ratingOf(id);
        case 'issues':return ['missing','clips'].includes(ratingOf(id));
        case 'all':return true;
        default:return ratingOf(id)===mode;
    }
}
function wardrobeCard(item,button){
    const card=span('wardrobeCard','');
    card.append(button);
    const id=item.id,note=ratingOf(id);
    if(note||reported.has(id)||extraChecks.has(id)){
        const tag=span('fitTag',fitLabels[note]||(reported.has(id)?'Reported':'Check'));
        tag.dataset.rating=note||'pending';
        button.firstElementChild.append(tag);
    }
    if(item.swatch){
        const dot=span('colourChip','');
        dot.style.backgroundColor=item.swatch;
        button.lastElementChild.prepend(dot);
    }
    button.title=(item.layer?item.layer+' layer / ':'')+item.label+' / '+id+(reported.has(id)?' / Missing torso or arms reported':extraChecks.has(id)?' / Untested colourway':'');
    if(reviewBuild){
        const star=control(stars[id]?'★':'☆',!!stars[id],()=>{
            const value=!stars[id];
            saveNote({op:'star',id,value},()=>{if(value)stars[id]=true;else delete stars[id]});
        });
        star.className='favourite';
        star.title=stars[id]?'Remove favourite':'Add favourite';
        star.setAttribute('aria-label',star.title+' '+item.label);
        star.disabled=!!comparison;
        card.append(star);
    }
    return card;
}
$('fitOpen').onclick=()=>{labVisible=!labVisible;renderStudio()};
$('fitPiece').onchange=()=>{fitFocus=$('fitPiece').value;renderStudio()};
$('fitExport').onclick=()=>{
    const lines=['JDM Clothing Lab | target build '+reviewBuild,'Sex\tItem\tVariant\tObservation\tPreset\tName'];
    for(const [key,entry] of Object.entries(reviews).sort(([a],[b])=>a.localeCompare(b))){
        const [sex,id,variant]=key.split(':');
        lines.push([sex==='1'?'Male':'Female',id,variant,entry.rating,entry.preset,piece(id)?.label||''].join('\t'));
    }
    $('fitReport').value=lines.join('\n');
    $('fitDialog').showModal();
};
$('fitSelect').onclick=()=>$('fitReport').select();
$('fitClose').onclick=()=>$('fitDialog').close();
$('shadePick').onchange=()=>{renderStudio();$('presetGrid').scrollTop=0};
$('stylePick').onchange=()=>{$('shadePick').value='';$('shadePick').onchange()};
$('showPick').onchange=()=>{$('stylePick').value='';$('stylePick').onchange()};
function resetPicks(){
    $('shadePick').value='';
    $('stylePick').value='';
    $('showPick').value='all';
}

let page=0, lastSearch;
const pageSize=60;
// Only labelled colourways of an exact style can share a card.
// The native pack/variant is separate. Each arrow selects a real catalogue ID.
function textureKey(item){
    const [name,colour]=item.label.split(' · ');
    if(!name||!colour)return item.id;
    return JSON.stringify([item.group,item.slot,item.sex,name,item.styleType]);
}
function textureGroups(items){
    const grouped=new Map();
    for(const item of items){
        const key=textureKey(item);
        if(!grouped.has(key))grouped.set(key,[]);
        grouped.get(key).push(item);
    }
    return grouped;
}
function texturePicker(styles,available){
    const selected=i=>wear[i.slot]===i.id;
    const item=available.find(i=>selected(i)&&i.id===fitFocus)||
        available.find(i=>selected(i)&&i.group===group)||available.find(selected);
    const textures=item&&styles.get(textureKey(item));
    const line=$('textureLine');
    line.hidden=locked();
    if(line.hidden)return;
    $('textureChip').hidden=!item;
    if(!textures){
        $('textureIndex').textContent='– / –';
        $('textureName').textContent='Select a style';
        $('textureName').title='';
        for(const id of ['texturePrev','textureNext']){
            const button=$(id);
            button.disabled=true;
            button.onclick=null;
            button.title='Select a style first';
        }
        return;
    }
    const pos=textures.indexOf(item);
    $('textureIndex').textContent=(pos+1)+' / '+textures.length;
    $('textureName').textContent=item.label;
    $('textureName').title=item.label+' / '+item.id;
    $('textureChip').style.backgroundColor=item.swatch||'transparent';
    for(const [id,step] of [['texturePrev',-1],['textureNext',1]]){
        const b=$(id),choice=textures[pos+step];
        b.disabled=!choice||!!comparison||previewed!==targetPreset;
        b.title=choice?.label||'';
        b.onclick=()=>{
            if(busy||b.disabled||!choice||!selected(item))return;
            fitFocus=choice.id;
            // A search or favourites filter may match only the old colour.
            if(!available.includes(choice)){
                group=choice.group;
                $('filter').value='';
                resetPicks();
                lastSearch=undefined;
            }
            tryItem(choice);
        };
    }
}

// Native select popups can be invisible in the in-game compositor.
const pedPopup=document.createElement('div'),pedIds=['pedAge','pedKind','pedArt'];
pedPopup.id='pedOptions';
pedPopup.hidden=true;
pedPopup.setAttribute('role','listbox');
document.body.append(pedPopup);
let pedTrigger;
function closePedMenu(){
    pedTrigger?.setAttribute('aria-expanded','false');
    pedTrigger=null;
    pedPopup.hidden=true;
}
function syncPedFilters(){
    closePedMenu();
    for(const id of pedIds){
        const select=$(id),button=$(id+'Button');
        button.textContent=select.selectedOptions[0]?.textContent||'';
        button.title=select.getAttribute('aria-label')+' · '+button.textContent;
        button.setAttribute('aria-label',button.title);
    }
}
function openPedFilter(button,select){
    const toggle=pedTrigger===button;
    closePedMenu();
    if(toggle||busy)return;
    pedTrigger=button;
    button.setAttribute('aria-expanded','true');
    pedPopup.setAttribute('aria-label',select.getAttribute('aria-label'));
    pedPopup.replaceChildren(...Array.from(select.options).filter(option=>!option.disabled).map(option=>{
        const item=document.createElement('button');
        item.type='button';
        item.dataset.value=option.value;
        item.textContent=option.textContent;
        item.setAttribute('role','option');
        item.setAttribute('aria-selected',String(option.selected));
        item.onclick=()=>{
            closePedMenu();
            button.focus({preventScroll:true});
            if(busy||option.selected)return;
            select.value=option.value;
            select.dispatchEvent(new Event('change'));
        };
        return item;
    }));
    const r=button.getBoundingClientRect(),width=Math.min(innerWidth-20,Math.max(r.width,210));
    const above=innerHeight-r.bottom<250&&r.top>innerHeight-r.bottom;
    Object.assign(pedPopup.style,{width:width+'px',left:Math.min(r.left,innerWidth-width-10)+'px',
        top:above?'auto':r.bottom+5+'px',bottom:above?innerHeight-r.top+5+'px':'auto',
        maxHeight:Math.min(310,(above?r.top:innerHeight-r.bottom)-16)+'px'});
    pedPopup.hidden=false;
    pedPopup.querySelector('[aria-selected=true]')?.focus();
}
for(const id of pedIds){
    const select=$(id),button=document.createElement('button');
    select.hidden=true;
    button.id=id+'Button';
    button.type='button';
    button.className='pedChoice';
    button.setAttribute('aria-haspopup','listbox');
    button.setAttribute('aria-expanded','false');
    button.setAttribute('aria-controls','pedOptions');
    button.onclick=()=>openPedFilter(button,select);
    button.onkeydown=e=>{
        if(e.key==='ArrowDown'||e.key==='ArrowUp'){e.preventDefault();openPedFilter(button,select)}
    };
    select.after(button);
}
pedPopup.onkeydown=e=>{
    const items=[...pedPopup.children],i=items.indexOf(document.activeElement);
    const next={ArrowDown:i+1,ArrowUp:i-1,Home:0,End:items.length-1}[e.key];
    if(e.key==='Escape'||e.key==='Tab'){
        pedTrigger?.focus({preventScroll:true});
        closePedMenu();
        if(e.key==='Tab')return;
    }else if(next!==undefined)items[(next+items.length)%items.length].focus();
    else return;
    e.preventDefault();e.stopPropagation();
};
document.addEventListener('pointerdown',e=>{
    if(pedTrigger&&!pedPopup.contains(e.target)&&!pedTrigger.contains(e.target))closePedMenu();
},true);
window.addEventListener('resize',closePedMenu);
document.addEventListener('scroll',e=>{if(pedTrigger&&!pedPopup.contains(e.target))closePedMenu()},true);
function resetPedFilters(){
    for(const id of pedIds)$(id).value='';
    syncPedFilters();
}
function configureModels(){
    const kinds=[...new Set(presets.map(i=>i.kind||'Presets'))].sort();
    $('pedKind').replaceChildren(new Option('All roles',''),...kinds.map(k=>new Option(k,k)));
    resetPedFilters();
}
function matchesPed(item){
    const [cell,age]=portraits[item.id]||[];
    const band=$('pedAge').value,kind=$('pedKind').value,photo=$('pedArt').value;
    return (!band||band===(age||'unknown'))&&(!kind||kind===(item.kind||'Presets'))&&
        (!photo||(photo==='yes')===(cell!=null));
}
// Sheet coordinates use 8 x 8 cells. A missing image keeps the category icon.
// Optional sheets are registered by the server operator alongside the indexes.
const sheetLoads=new Map();
function cardImage(art,item,models){
    if(!document.documentElement.hasAttribute('data-media'))return;
    const cell=models?portraits[item.id]?.[0]:wardrobeArt[item.id];
    if(cell==null)return;
    const src='media/'+(models?'peds':'style')+'-'+Math.floor(cell/64)+'.webp';
    if(!sheetLoads.has(src)){
        const img=new Image();
        sheetLoads.set(src,new Promise(done=>{
            img.onload=()=>done(true);
            img.onerror=()=>{sheetLoads.delete(src);done(false)};
            img.src=src;
        }));
    }
    sheetLoads.get(src).then(ok=>{
        if(!ok||!art.isConnected)return;
        const image=span(models?'portrait':'garment','');
        image.style.backgroundImage='url("'+src+'")';
        image.style.backgroundPosition=(cell%8)*100/7+'% '+(Math.floor(cell/8)%8)*100/7+'%';
        image.dataset.cell=cell;
        art.prepend(image);
    });
}
for(const id of ['pedAge','pedKind','pedArt'])$(id).onchange=()=>{
    if(!busy){page=0;renderStudio();$('presetGrid').scrollTop=0}
};
$('clearPeds').onclick=()=>{
    resetPedFilters();$('filter').value='';page=0;renderStudio();$('presetGrid').scrollTop=0;
};
function renderCatalogue(choices,models,groups){
    const textures=!models&&['Clothing','Accessories'].includes(category);
    const styles=textures?textureGroups(choices):null;
    $('textureLine').hidden=true;
    const oldTop=$('categoryRail').scrollTop;
    const vertical=!$('categoryRail').hidden;
    const entries=[];
    for(const k of groups){
        const b=control(models?(k==='Men'?'Male':'Female'):k,group===k,()=>{
            $('wearSolo').hidden=true;group=k;resetPicks();$('filter').value='';$('presetGrid').scrollTop=0;
            renderStudio();if(!models)setFrame(cameraFor(k));
        });
        const members=choices.filter(i=>i.group===k);
        if(vertical){
            b.replaceChildren(symbol(categoryIcon(k)),span('categoryLabel',models?(k==='Men'?'Male':'Female'):k));
            b.title=k+' · '+(textures?new Set(members.map(textureKey)).size:members.length)+' choices';
        }else b.append(span('total',members.length));
        b.dataset.category=k;
        entries.push(b);
    }
    const tabs=$('groups');
    const focused=tabs.contains(document.activeElement);
    tabs.replaceChildren(...entries);
    if(vertical)$('categoryRail').scrollTop=oldTop;
    if(focused)tabs.querySelector('[aria-pressed=true]')?.focus({preventScroll:true});
    const query=$('filter').value.trim().toLowerCase();
    $('filter').placeholder=models?'Search NPC, job or model ID':'Search by name or colour';
    const mode=fitTools(choices,models,query);
    const style=models||$('stylePick').disabled?'':$('stylePick').value;
    const shade=models?'':$('shadePick').value;
    const terms=query.split(/\s+/).map(t=>t.replace(/^0x(?=[a-f0-9]{8}$)/,''));
    const available=choices.filter(i=>{
        if(models&&!matchesPed(i))return false;
        if((models||(!query&&['all','new'].includes(mode)))&&i.group!==group)return false;
        if(!models&&shade&&shadeFor(i)!==shade)return false;
        if(!models&&(!showPiece(i,mode)||(style&&family(i)!==style)))return false;
        if(!query)return true;
        const text=[i.label,i.kind,i.code,i.model,i.group,i.id,models?portraits[i.id]?.[1]:''].join(' ').toLowerCase();
        return terms.every(term=>text.includes(term));
    });
    // Keep preferred presets first, then show the exact photo matches.
    if(models){
        const rank=i=>!i.code?0:portraits[i.id]?.[0]!=null?1:2;
        available.sort((a,b)=>rank(a)-rank(b));
    }
    const visible=textures?[...textureGroups(available).values()].map(items=>
        items.find(i=>wear[i.slot]===i.id)||items[0]):available;
    if(textures)texturePicker(styles,available);
    const searchKey=JSON.stringify([category,group,query,mode,style,shade]);
    if(searchKey!==lastSearch){
        lastSearch=searchKey;
        const current=visible.findIndex(i=>i.id===(models?targetPreset:fitFocus));
        page=Math.max(0,Math.floor(current/pageSize));
    }
    const pages=Math.ceil(visible.length/pageSize);
    page=Math.max(0,Math.min(page,pages-1));
    $('pages').hidden=pages<=1;
    $('pagePosition').textContent=(page+1)+' / '+pages;
    $('pageBack').disabled=page===0;
    $('pageNext').disabled=page>=pages-1;
    const turn=step=>{page+=step;renderStudio();$('presetGrid').scrollTop=0};
    $('pageBack').onclick=()=>turn(-1);
    $('pageNext').onclick=()=>turn(1);
    const start=page*pageSize;
    const cards=visible.slice(start,start+pageSize).map((item,index)=>{
        const selected=models?targetPreset===item.id:wear[item.slot]===item.id;
        const b=control('',selected,()=>tryItem(item));
        b.dataset.item=item.id;
        if(!models){
            b.classList.add('pieceChoice');
            b.onclick=()=>{
                if(busy&&!applyingPieces)return;
                fitFocus=item.id;
                const view=cameraFor(item.group);
                if(frame!==view)setFrame(view);
                tryItem(item);
            };
        }
        const [name,colour]=item.label.split(' · ');
        const art=span('art','');
        const key=Object.keys(colours).find(c=>(colour||name).toLowerCase().includes(c));
        if(item.swatch||key)art.style.color=item.swatch||colours[key];
        art.append(symbol(textures?categoryIcon(item.group):icons[item.slot]?item.slot:category));
        cardImage(art,item,models);
        art.append(span('badge',selected?(previewed?'ON NOW':'TRYING'):String(start+index+1).padStart(2,'0')));
        const variants=textures&&styles.get(textureKey(item));
        if(variants?.length>1)art.append(span('textureBadge',variants.length+' colours'));
        b.append(art,span('caption',name),span('variant',colour||item.kind||item.group));
        b.title=models?[item.label,item.code,item.model].filter(Boolean).join(' / '):item.label;
        b.disabled=!!comparison;
        return models?b:wardrobeCard(item,b);
    });
    $('presetGrid').replaceChildren(...cards);
    if(!cards.length)$('presetGrid').textContent='No matches for this model.';
    $('count').textContent=textures?visible.length+(visible.length===1?' style':' styles'):available.length+' choices';
    const options=available.filter(i=>i.id!==targetPreset && wear[i.slot]!==i.id &&
            (models||(!reported.has(i.id)&&!['missing','clips'].includes(ratingOf(i.id)))));
    $('random').disabled=!options.length||!!comparison;
    $('random').onclick=()=>{
        if(!busy&&options.length){
            const choice=options[Math.floor(Math.random()*options.length)];
            if(!models)fitFocus=choice.id;
            tryItem(choice);
        }
    };
}
function offerSingleLayer(requested,next,conflict){
    if(!requested?.layer||!conflict||next[requested.slot]!==requested.id)return;
    const other=values(next).map(piece).find(i=>i?.layer&&i.layer!==requested.layer);
    if(!other||!conflict[other.layer])return;
    const solo=$('wearSolo'),preset=targetPreset;
    const name=i=>({Tops:'top',Shirts:'shirt',Hoodies:'hoodie',Jackets:'jacket',Vests:'vest',Sweatshirts:'sweatshirt'})[i.group]||i.group;
    solo.textContent='Wear '+name(requested)+' without '+name(other);
    solo.title=requested.label+' / Remove '+other.label;
    solo.hidden=false;
    solo.onclick=()=>{
        if(busy||comparison||locked()||previewed!==preset||solo.hidden)return;
        const choice={...next,...conflict[other.layer]};
        delete choice[other.slot];
        fitFocus=requested.id;
        run(()=>changeLook(preset,choice));
    };
}
async function changeLook(id,next,track=true,nextBody=body,requested=null,restore=null){
    if(locked())return false;
    const previous=snapshot(), valid=!!previewed, previousControls=bodyControls;
    body=nextBody.slice();
    const result=await previewPreset(id,{...next},false,restore,true);
    if(!previewed)body=previous.body;
    if(result?.stopRetry)return false;
    if(result?.unchanged && previous.id===id && valid){
        wear=previous.wear;
        previewed=previous.id;
        bodyControls=previousControls;
        setPreviewCover(false);
        renderStudio();
        return false;
    }
    if(!previewed){
        const why=$('previewStatus').textContent;
        if(valid){
            if ((await previewPreset(previous.id,previous.wear,false,previous))?.stopRetry) return false;
            if(previewed){
                $('previewStatus').textContent=why+' Previous look restored.';
                offerSingleLayer(requested,next,result?.layerConflict);
                return false;
            }
        }
        $('previewStatus').textContent=why+' Check Part IDs.';
        return false;
    }
    preserveWear=false;
    if(track&&!same(previous,snapshot())&&valid){
        past.push(previous);if(past.length>25)past.shift();future=[];
    }
    if(category==='Appearance')group=model(targetPreset).group;
    renderStudio();return true;
}
function stepHistory(from,to){
    if(!from.length||comparison||busy||locked())return;
    run(async()=>{
        const prev=snapshot(),target=from.at(-1);
        if(await changeLook(target.id,target.wear,false,target.body,null,target)){to.push(prev);from.pop();renderStudio();}
    });
}
$('undo').onclick=()=>stepHistory(past,future);
$('redo').onclick=()=>stepHistory(future,past);
$('compare').onclick=()=>run(async()=>{
    const before=snapshot(),target=comparison||originalDraft;
    if(await changeLook(target.id,target.wear,false,target.body,null,target)){comparison=comparison?null:before;renderStudio();}
});
$('filter').oninput=()=>{renderStudio();$('presetGrid').scrollTop=0};
$('groups').onwheel=e=>{
    if(!$('categoryRail').hidden)return;
    e.preventDefault();$('groups').scrollLeft+=e.deltaY;
};
document.addEventListener('keydown',e=>{
    if($('editor').hidden||e.target.tagName==='INPUT'||busy)return;
    if(e.ctrlKey&&e.key.toLowerCase()==='z'){e.preventDefault();$(e.shiftKey?'redo':'undo').click()}
    if(e.ctrlKey&&e.key.toLowerCase()==='y'){e.preventDefault();$('redo').click()}
});
let drag,angle=0,update;
for(const id of ['zoom','light']){
    const input=$(id);
    bindRange(input.closest('label'),input);
}
const area=$('rotateArea');
function endOrbit(e){
    if(!drag || (e?.pointerId!=null && drag.id!==e.pointerId))return;
    const id=drag.id;
    drag=undefined;
    if(area.hasPointerCapture?.(id))area.releasePointerCapture(id);
}
area.onpointerdown=e=>{
    if(e.button!==0||!e.isPrimary||busy||activeRange)return;
    endOrbit();
    e.preventDefault();
    drag={id:e.pointerId,x:e.clientX};
    try{area.setPointerCapture(e.pointerId)}catch{}
};
area.onlostpointercapture=endOrbit;
for(const type of ['pointerup','pointercancel','mouseup','blur','pagehide'])
    window.addEventListener(type,endOrbit,true);
document.addEventListener('visibilitychange',()=>{if(document.hidden)endOrbit()});
window.addEventListener('pointermove',e=>{
    if(!drag||e.pointerId!==drag.id)return;
    if(!(e.buttons&1)||busy||activeRange||$('editor').hidden)return endOrbit(e);
    angle+=(e.clientX-drag.x)*.42;drag.x=e.clientX;
    if(!update)update=requestAnimationFrame(()=>{update=0;if(!busy&&!$('editor').hidden)void scene('camera',{angle})});
},true);

// Centre on the clear part of the game, including the optional Wearing panel.
function studioLayout(){
    if(!$('picker').hidden){
        const r=$('rosterScene').getBoundingClientRect();
        if(r.width&&r.height)return {x:(r.left+r.right)/(2*innerWidth),y:(r.top+r.bottom)/(2*innerHeight),
            w:r.width/innerWidth,h:r.height/innerHeight,aspect:innerWidth/innerHeight};
    }
    if($('editor').hidden)return {x:.5,y:.5,w:1,h:1,aspect:innerWidth/innerHeight};
    const box=area.getBoundingClientRect(),panel=$('wearing');
    let right=box.right;
    if(!panel.hidden&&!wearingFolded){
        const edge=panel.getBoundingClientRect().left-10;
        if(edge>box.left+100)right=Math.min(right,edge);
    }
    return {x:(box.left+right)/(2*innerWidth),y:(box.top+box.bottom)/(2*innerHeight),
        w:(right-box.left)/innerWidth,h:box.height/innerHeight,aspect:innerWidth/innerHeight};
}
let resizeFrame;
function refreshLayout(){
    cancelAnimationFrame(resizeFrame);
    resizeFrame=requestAnimationFrame(()=>{
        if(busy||$('app').hidden||labDialog.open)return;
        if(!$('editor').hidden||(!$('picker').hidden&&!$('app').classList.contains('roster-covering')))void scene('camera');
    });
}
const layoutObserver=new ResizeObserver(refreshLayout);
layoutObserver.observe(area);
layoutObserver.observe($('rosterScene'));
layoutObserver.observe($('wearing'));
window.addEventListener('resize',refreshLayout);
$('foldWearing').addEventListener('click',refreshLayout);
area.onwheel=e=>{
    e.preventDefault();if(busy)return;
    $('zoom').value=Number($('zoom').value)-Math.sign(e.deltaY)*.1;
    $('zoom').dispatchEvent(new Event('input'));
};
function cameraFor(key) {
    if (key==='Tattoos' || key==='Nails' || key==='Chest hair') return 'upper';
    if (['Hair & style','Details'].includes(category) || ['Glasses','Earrings','Hats','Masks','Helmets'].includes(key)) return 'face';
    if(['Shoes','Socks'].includes(key))return 'feet';
    if(['Trousers','Shorts','Skirts','Leggings'].includes(key))return 'legs';
    if(category==='Body')return key==='Legs'?'legs':key==='Build'?'body':'upper';
    if(category==='Appearance')return 'body';
    return 'upper';
}

function selectSection(key) {
    $('wearSolo').hidden=true;
    resetPicks();category = key; $('filter').value=''; $('presetGrid').scrollTop=0;
    group = key === 'Appearance' ? model(targetPreset).group : undefined;
    renderStudio();
    setFrame(cameraFor(group));
}

// The native accepts only one outfit operation at a time. While it works,
// keep the newest choice per layer and retain independent accessory edits.
const pendingPieces=new Map();
let applyingPieces=false;
function nextWear(item){
    const next={...wear};
    if(next[item.slot]===item.id)delete next[item.slot];
    else{
        if(item.layer)for(const [slot,id] of Object.entries(next)){
            if(id!=='off'&&piece(id)?.layer===item.layer)delete next[slot];
        }
        next[item.slot]=item.id;
    }
    return next;
}
function tryItem(item){
    if(comparison||locked())return;
    if(item.model){
        if(!busy)run(()=>changeLook(item.id,{...rules.defaults?.[item.id]},true,body,item));
        return;
    }
    if(busy&&!applyingPieces)return;
    const key=item.layer||item.slot;
    pendingPieces.set(key,item);
    if(applyingPieces){
        for(const b of $('presetGrid').querySelectorAll('.pieceChoice')){
            const row=piece(b.dataset.item);
            b.classList.toggle('queued',pendingPieces.get(row.layer||row.slot)===row);
        }
        $('previewStatus').textContent='Next up · '+item.label;
        return;
    }
    run(async()=>{
        applyingPieces=true;
        $('editor').classList.add('applyingPieces');
        try{
            while(pendingPieces.size){
                const [key,choice]=pendingPieces.entries().next().value;
                pendingPieces.delete(key);
                if(!await changeLook(targetPreset,nextWear(choice),true,body,choice))break;
            }
        }finally{
            pendingPieces.clear();
            applyingPieces=false;
            $('editor').classList.remove('applyingPieces');
        }
    });
}

async function previewDefault(id, message) {
    await previewPreset(id, {});
    if (previewed) $('previewStatus').textContent = message+' Default outfit loaded. You can finish or keep editing.';
}

let lastClothingError='';
async function previewPreset(id,next,reposition=false,restore=null,deferRender=false) {
    $('wearSolo').hidden=true;
    if(id!==targetPreset||reposition)lastClothingError='';
    const switchingModel = reposition || !previewed || previewed !== id;
    if (switchingModel) setPreviewCover(true, 'Preparing character…');
    targetPreset = id;
    wear = next;
    previewed = undefined;
    if(switchingModel)renderStudio();
    else {
        ++wearingSerial;
        clearTimeout(wearingTimer);
        $('saveCharacter').disabled=true;
        for(const button of $('presetGrid').querySelectorAll('.pieceChoice')){
            button.classList.toggle('queued',values(next).includes(button.dataset.item));
        }
    }
    $('previewStatus').textContent = 'Applying look…';
    const saved=rows.get(editing);
    const hair=restore?.hair??(saved?.preset===id?saved.hair:undefined);
    const styles=restore?.styles??(!switchingModel?nativeStyles:undefined)??(saved?.preset===id?saved.styles:undefined);
    const result = await scene('preview',{preset:id,wear,body,hair,styles,restoreStyles:!!restore,frame,reposition});
    if(result.ok){hairProfile=result.hair||hair;nativeStyles=result.styles||styles}
    if(!result.ok&&result.error){
        const attempted=Object.entries(next).map(([key,value])=>key+'='+value).join(', ');
        lastClothingError='Last rejected preview · '+id+'\n'+result.error+'\nRequested '+(attempted||'default outfit')+'\n\n';
    }
    if(result.ok&&result.appliedWear)wear={...result.appliedWear};
    bodyControls=result.bodyControls;
    previewed = result.ok ? id : undefined;
    setPreviewCover(switchingModel&&!result.ok, result.error || 'Preparing character…');
    $('previewStatus').textContent = result.ok ? result.warning || wardrobeUnavailable || '' : result.error || 'Choose another option to retry.';
    if(!deferRender||!result.ok)renderStudio();
    return result;
}

async function openEditor(slot) {
    editing = slot;past=[];future=[];comparison=null;originalDraft=null;angle=0;$('filter').value='';
    previewed = undefined;
    const row = rows.get(slot);
    body=bodyOf(row);
    resetPedFilters();
    form.reset();$('light').value=2.4;$('zoom').value=1;
    for(const id of ['zoom','light'])$(id).refreshFill();
    const readOnly = Boolean(row?.preset && !rules.editing);
    $('identity').hidden = Boolean(row);
    $('identity').disabled = Boolean(row);
    $('description').value = row?.description || '';
    $('description').disabled = readOnly;
    $('editor').classList.toggle('readonly',readOnly);
    $('editorSlot').textContent = row ? row.first_name + ' ' + row.last_name : 'Slot ' + slot;
    $('editorTitle').textContent = row ? 'Appearance' : 'New character';
    category = 'Appearance';
    resetPicks();labVisible=false;fitFocus='';lastSearch=undefined;
    targetPreset = row?.preset || presets.find(allowed)?.id;
    if(!targetPreset||!model(targetPreset))throw Error('No compatible character model is available.');
    group = model(targetPreset).group;
    frame = 'body';
    const initial = {...(row?.preset ? row.wear : rules.defaults?.[targetPreset])};
    for (const [slot,id] of Object.entries(initial)) {
        if (slot.startsWith('off:')&&id==='off') continue;
        if (!piece(id) || !allowed(piece(id))) delete initial[slot];
    }
    setPreviewCover(true, 'Preparing character…');
    show('editor');
    if (!row) form.elements.first_name.focus();
    markFrame();
    const firstPreview=await previewPreset(targetPreset,{...initial},true);
    preserveWear=false;
    if(!previewed && !firstPreview?.stopRetry && values(initial).length){
        await previewDefault(targetPreset,$('previewStatus').textContent);
        preserveWear=!!row?.preset;
        if(preserveWear) $('previewStatus').textContent='Showing the preset. Finish keeps your saved outfit. Choose Reset outfit to clear it.';
    }

    originalDraft=snapshot();renderStudio();
}

// rage.tools Leonida image bounds in game metres, north up.
const mapBounds={west:-11264,north:10752,width:15360,height:19968};
function positionMap(){
    const view=$('mapViewport'),canvas=$('mapCanvas');
    if(!view.clientWidth||!view.clientHeight)return;
    const points=spawns.filter(s=>Number.isFinite(s.x)&&Number.isFinite(s.y)).map(s=>({x:s.x-mapBounds.west,y:mapBounds.north-s.y}));
    if(!points.length)return;
    const xs=points.map(p=>p.x),ys=points.map(p=>p.y);
    const w=view.clientWidth,h=view.clientHeight;
    const minX=Math.min(...xs),maxX=Math.max(...xs),minY=Math.min(...ys),maxY=Math.max(...ys);
    const scale=Math.min(w*.74/Math.max(maxX-minX,4500),h*.70/Math.max(maxY-minY,4500));
    const width=mapBounds.width*scale,height=mapBounds.height*scale;
    const origin=(size,total,centre)=>total<size?(size-total)/2:Math.min(0,Math.max(size-total,size/2-centre*scale));
    Object.assign(canvas.style,{width:width+'px',height:height+'px',
        left:origin(w,width,(minX+maxX)/2)+'px',top:origin(h,height,(minY+maxY)/2)+'px'});
}
new ResizeObserver(positionMap).observe($('mapViewport'));
function selectSpawn(id){
    const selectedSpawn=spawns.find(s=>s.id===id)||spawns[0];
    destination=selectedSpawn.id;
    for(const el of document.querySelectorAll('#spawn [data-destination]')){
        el.setAttribute('aria-pressed',String(el.dataset.destination===destination));
    }
    $('mapName').textContent=selectedSpawn.label;
}
function openSpawn(){
    if(!spawns.length)throw new Error('No spawn locations are configured.');
    const row=rows.get(selected);
    $('spawnCharacter').textContent=row.first_name+' '+row.last_name;
    $('spawnGrid').replaceChildren();
    $('mapPins').replaceChildren();
    for(const [index,spawn] of spawns.entries()){
        const number=String(index+1).padStart(2,'0');
        const choose=()=>{if(!readyEntry)selectSpawn(spawn.id)};
        const card=control('',false,choose),pin=control(number,false,choose);
        card.dataset.destination=pin.dataset.destination=spawn.id;
        card.className='arrivalCard';
        const text=span('arrivalInfo','');
        text.append(span('arrivalName',spawn.label),span('arrivalDetail',spawn.detail||''));
        card.append(span('arrivalNumber',number),text,span('arrivalTick','\u2713'));
        $('spawnGrid').append(card);
        if(!Number.isFinite(spawn.x)||!Number.isFinite(spawn.y))continue;
        const x=(spawn.x-mapBounds.west)/mapBounds.width,y=(mapBounds.north-spawn.y)/mapBounds.height;
        if(x<0||x>1||y<0||y>1)continue;
        pin.style.left=x*100+'%';pin.style.top=y*100+'%';
        pin.setAttribute('aria-label',spawn.label);
        pin.title=spawn.label;
        $('mapPins').append(pin);
    }
    selectSpawn(destination);
    show('spawn');
    positionMap();
}

function hidePedMenu(){
    pedMenuId=undefined;
    $('back').textContent='Back';
    $('app').hidden=true;
    show('loading');
    setPreviewCover(false);
}
$('back').addEventListener('click', () => run(async () => {
    if(pedMenuId){
        const result=await scene('pedCancel');
        if(!result.ok)throw Error('Wait for the preview to finish.');
        hidePedMenu();
        return;
    }
    await scene('close');
    await picker();
}));
$('backToSlots').addEventListener('click', () => {
    if (!busy && !readyEntry) run(picker);
});
$('retry').addEventListener('click', start);
$('editAppearance').addEventListener('click', () => run(() => openEditor(selected)));
$('continue').addEventListener('click', () => run(async () => {
    const row = rows.get(selected);
    if (!row) return;
    if (row.preset) openSpawn();
    else await openEditor(selected);
}));
for (const [id, turn] of [['turnLeft', 'left'], ['turnRight', 'right']]) {
    $(id).addEventListener('click', () => run(() => {angle+=turn==='left'?-30:30;return scene('camera',{angle})}));
}
for(const [id,turn] of [['rosterLeft','left'],['rosterRight','right'],['rosterFront',null]]){
    $(id).onclick=()=>run(()=>scene('camera',turn?{turn}:{reset:true}));
}
function markFrame() {
    for (const button of $('frames').children) button.setAttribute('aria-pressed',String(button.dataset.frame===frame));
}
let viewRequest=0;
async function setFrame(value) {
    const token=++viewRequest;
    try{
        const result=await scene('camera',{frame:value});
        if(token!==viewRequest||$('editor').hidden)return;
        if(!result?.ok)throw Error('Preview busy. Try the view again.');
        frame=result.frame||value;
        markFrame();
    }catch(error){
        if(token===viewRequest)$('previewStatus').textContent=error.message;
    }
}
for (const button of $('frames').children) button.onclick = ()=>setFrame(button.dataset.frame);
for (const key of ['zoom','light']) $(key).oninput = ()=>scene('camera',{[key]:Number($(key).value)});
$('homeCamera').onclick = () => {
    angle=0;$('zoom').value = 1;
    $('light').value = 2.4;
    frame = 'body';
    markFrame();
    for(const id of ['zoom','light'])$(id).refreshFill();
    void scene('camera',{reset:true});
};
$('reset').onclick = ()=>run(()=>changeLook(targetPreset,{}));
// Probes are deliberately separate from the character form and undo history.
const labDialog=$('faceLab'), labRange=$('labRange');
let scan,visibleControls=[],selectedControl,pump,queuedProbe,previousView;
const labMessage=text=>$('labMsg').textContent=text;
// Observations from one man-yoga test. No saved offsets or assumed symmetry.
const yogaHints={
    '6f577982':['Head','Lip gap / teeth'],
    '64ca147f':['Head','Ear height or size'],
    '82d6a3b7':['Head','Upper ear projection A'],
    'c092b82e':['Head','Ear projection B'],
    'd3eecd24':['Head','Ear projection C'],
    'e9dd4978':['Head','Opposite ear projection'],
    'af56d3b2':['Head','Apparent head scale'],
    '1192d2c0':['Accessories','Glasses pivot'],
    '6efed173':['Accessories','Glasses nose position'],
    '8118c803':['Accessories','Glasses distance A'],
    '9c372e56':['Accessories','Glasses distance B'],
    'e2b7f313':['Accessories','Glasses eye height'],
    'e196ba4a':['Accessories','Possible chain position']
};
const hintFor=c=>scan.model.toUpperCase()==='91E16AFB10DB2C21'?yogaHints[c.id]:undefined;
const identify=c=>c.nativeName?c.nativeName.replaceAll('_',' ')+(c.less?' (-)':' (+)'):hintFor(c)?hintFor(c)[1]+" (tentative)":c.known?measures[c.known.index-1]+(c.known.side===2?' (-)':' (+)'):'Unmapped';
async function labCall(op,fields={}){
    const reply=await scene('faceLab',{op,token:scan?.token,...fields});
    if(!reply.ok)throw Error(reply.error||'Request failed. Try again.');
    return reply;
}
function labReport(){
    $('labReport').value=['JDM Face Lab | '+scan.model+' | '+targetPreset,
        'Control ID | Original value | Mapping | Observation',
        ...scan.controls.map(c=>[c.id,c.base.toFixed(4),identify(c),c.note].join(' | '))].join('\n');
}
function probe(value){
    labRange.value=value;labRange.refreshFill();
    $('labNumber').textContent=(value>0?'+':'')+(value/100).toFixed(2);
    if(!selectedControl)return;
    queuedProbe={id:selectedControl.id,offset:value};
    if(!pump)pump=(async()=>{
        while(queuedProbe){
            const current=queuedProbe;queuedProbe=null;
            try{await labCall('try',current)}
            catch(e){labMessage(e.message)}
        }
    })().finally(()=>{pump=null});
}
function chooseControl(index){
    if(selectedControl)probe(0);
    selectedControl=visibleControls[index];
    const c=selectedControl;
    $('labChoice').selectedIndex=c?index:-1;
    for(const id of ['labRange','labZero','labNote','labSave'])$(id).disabled=!c;
    $('labPrev').disabled=!c||index<=0;
    $('labNext').disabled=!c||index>=visibleControls.length-1;
    $('labBase').textContent=c?(index+1)+' / '+visibleControls.length+'  ·  '+c.id+'  ·  Base '+c.base.toFixed(4):'No matches. Try All controls or another ped.';
    $('labHint').textContent=c&&hintFor(c)?'Tentative · '+hintFor(c)[1]:'';
    $('labNote').value=c?.note||'';
    labMessage('');
    labRange.value=0;labRange.refreshFill();$('labNumber').textContent='0.00';
}
function filterControls(){
    const filter=$('labFilter').value,text=$('labFind').value.trim().toLowerCase().replace(/^0x/,'');
    const include=c=>filter==='all'||(filter==='notes'&&c.note)||(filter==='new'&&!c.known)||
        (filter==='unknown'&&!c.known&&!c.note&&!hintFor(c))||hintFor(c)?.[0]===filter;
    visibleControls=scan.controls.filter(c=>include(c)&&
        [c.id,identify(c),c.note].join(' ').toLowerCase().includes(text));
    $('labChoice').replaceChildren(...visibleControls.map(c=>new Option(c.id+' · '+(hintFor(c)?.[1]||c.note||identify(c)),c.id)));
    chooseControl(0);
}
$('labFilter').onchange=$('labFind').oninput=filterControls;
$('labChoice').onchange=()=>chooseControl($('labChoice').selectedIndex);
$('labPrev').onclick=()=>chooseControl($('labChoice').selectedIndex-1);
$('labNext').onclick=()=>chooseControl($('labChoice').selectedIndex+1);
$('labZero').onclick=()=>probe(0);
$('labSelect').onclick=()=>{$('labReport').focus();$('labReport').select()};
$('labSave').onclick=async()=>{
    const c=selectedControl,note=$('labNote').value.trim();
    if(!c)return;
    try{
        await labCall('note',{id:c.id,note});
        c.note=note;labReport();
        if(c===selectedControl){
            $('labChoice').selectedOptions[0].textContent=c.id+' · '+(hintFor(c)?.[1]||note||identify(c));
            labMessage(note?'Note saved locally.':'Note removed.');
        }
    }catch(e){labMessage(e.message)}
};
bindRange($('labRow'),labRange);
labRange.oninput=()=>probe(Number(labRange.value));
const lamp=$('labLamp');
bindRange($('labLampRow'),lamp);
lamp.oninput=()=>{
    $('labLampValue').textContent=lamp.value;
    void scene('camera',{light:Number(lamp.value)});
};
function markLabView(view){
    for(const button of $('labViews').children)button.setAttribute('aria-pressed',String(button.dataset.view===view));
}
for(const button of $('labViews').children)button.onclick=()=>{
    markLabView(button.dataset.view);
    void scene('camera',{frame:button.dataset.view,zoom:1});
};
let labAngle=0;
for(const [id,turn] of [['labLeft',-30],['labFront',0],['labRight',30]]){
    $(id).onclick=()=>{labAngle=turn?labAngle+turn:0;void scene('camera',{angle:labAngle})};
}
$('labOpen').onclick=()=>run(async()=>{
    if(!previewed||comparison||locked())return;
    scan=await labCall('scan');
    scan.controls=values(scan.controls).sort((a,b)=>Number(!!a.known)-Number(!!b.known)||a.id.localeCompare(b.id));
    const count=scan.controls.filter(c=>!c.known).length;
    $('labModel').textContent=scan.model+' · '+count+' unmapped of '+scan.controls.length;
    for(const name of ['Head','Accessories']){
        const opt=Array.from($('labFilter').options).find(o=>o.value===name);
        opt.hidden=!scan.controls.some(c=>hintFor(c)?.[0]===name);
    }
    $('labFilter').value=scan.controls.some(c=>hintFor(c)?.[0]==='Head')?'Head':count?'new':'all';$('labFind').value='';
    previousView={frame,angle,zoom:Number($('zoom').value),light:Number($('light').value)};
    labAngle=0;selectedControl=null;
    labDialog.showModal();filterControls();labReport();
    markLabView('face');lamp.refreshFill();$('labLampValue').textContent=lamp.value;
    await scene('camera',{frame:'face',angle:0,zoom:1,light:Number(lamp.value)});
});
async function leaveLab(){
    if($('labExit').disabled)return;
    $('labExit').disabled=true;labRange.disabled=true;
    try{
        if(pump)await pump;
        await labCall('leave');
    }catch(e){$('previewStatus').textContent=e.message+' Reapplying your body.';updateBody()}
    finally{
        scan=selectedControl=null;labDialog.close();$('labExit').disabled=false;
        void scene('camera',previousView);
    }
}
$('labExit').onclick=leaveLab;
labDialog.oncancel=e=>{e.preventDefault();void leaveLab()};
labDialog.onkeydown=e=>e.stopPropagation();

$('partIds').onclick=()=>run(async()=>{
    const data=await scene('parts');
    $('partReport').value=lastClothingError+(data.report||'Outfit data unavailable.');
    $('partsDialog').showModal();
});
$('selectReport').onclick=()=>{$('partReport').focus();$('partReport').select()};
$('closeParts').onclick=()=>$('partsDialog').close();
$('removeSlot').onclick = ()=>{
    if (busy) return;
    const row = rows.get(selected);
    $('removeTitle').textContent = 'Remove '+row.first_name+' '+row.last_name+'?';
    $('archiveDialog').showModal();
};
$('cancelRemove').onclick = ()=>$('archiveDialog').close();
$('confirmRemove').onclick = ()=>run(async()=>{
    $('archiveDialog').close();
    const result = await request('archive',{slot:selected,citizen:rows.get(selected).citizen_id,confirm:true});
    if (!result.ok) throw new Error(result.error || 'Could not remove that character.');
    await loadSlots();
});
$('enterCity').addEventListener('click', () => run(async () => {
    if (!readyEntry) {
        status('Loading your spawn…');
        const prepared = await request('prepare', {slot: selected, destination});
        if (!prepared.ok) throw new Error(prepared.error || 'Could not prepare your spawn.');
        const staged = await scene('stage', prepared);
        if (!staged.ok) throw new Error(staged.error || 'Could not load that spawn.');
        readyEntry = prepared.ticket;
        $('backToSlots').disabled = true;
    }
    const result = await request('enter', {slot: selected, ticket: readyEntry});
    if (!result.ok) {
        // A confirmed rejection allows another choice. A missing reply may have committed, so retry its ticket.
        if (result.retry !== true) {
            readyEntry = undefined;
            $('backToSlots').disabled = false;
        }
        throw new Error(result.error || 'Could not select that character.');
    }
    $('app').hidden = true;
}));
form.addEventListener('invalid',()=>selectSection('Appearance'),true);
form.addEventListener('submit', event => {
    event.preventDefault();
    run(async () => {
        if (comparison) throw new Error('Return to edit before finishing.');
        if (!previewed || previewed !== targetPreset) throw new Error('Load an appearance before saving.');
        const saved = rows.get(editing);
        const storedWear = catalogue.length && !preserveWear ? {...wear} : (saved?.preset === previewed ? saved.wear || {} : {});
        if (!pedMenuId && saved?.preset && (!rules.editing || (saved.preset === previewed && JSON.stringify(saved.styles)===JSON.stringify(nativeStyles) && JSON.stringify(saved.hair)===JSON.stringify(hairProfile) && String(bodyOf(saved))===String(body) && saved.description === $('description').value.trim() && JSON.stringify(saved.wear) === JSON.stringify(storedWear)))) {
            await scene('close');
            selected = editing;
            openSpawn();
            return;
        }
        const fields = {styles:preserveWear?saved?.styles:nativeStyles,hair:preserveWear?saved?.hair:hairProfile,body:bodyReady?body:undefined,preset: previewed,slot:editing,wear:storedWear,description:$('description').value.trim(),revision:saved?.revision || 0};
        const existing = rows.has(editing);
        if (!existing) {
            fields.first_name = form.elements.first_name.value.trim();
            fields.last_name = form.elements.last_name.value.trim();
        }
        if(pedMenuId){
            const result=await request('pedSave',{...fields,menu:pedMenuId});
            if(!result.ok)throw Error(result.error||'Cannot save appearance.');
            hidePedMenu();
            return;
        }
        const result = await request(existing ? 'appearance' : 'create', fields);
        if (!result.ok) throw new Error(result.error || 'Could not save that character.');
        await scene('close');
        await loadSlots(result.saved, true);
    });
});


function start() {
    if (typeof GetParentResourceName !== 'function') return;
    run(async () => {
        $('app').hidden = true;
        let ready;
        try {
            do {
                ready = await post('characterInterface', {version: 2});
                if (ready.waiting) await new Promise(resolve => setTimeout(resolve, 250));
            } while (ready.waiting);
        } finally {
            $('app').hidden = !!ready?.entered;
        }
        if (!ready.ok) throw new Error('The game did not open the character interface.');
        if (ready.entered) {
            $('app').hidden = true;
            return;
        }
        catalogue=values(ready.wardrobe);
        wardrobeUnavailable=catalogue.length?'':(ready.wardrobeError || 'This client lacks individual clothing support.')+' Presets remain available and saved outfits are kept.';
        $('labOpen').hidden=!ready.faceLab;
        bodyMode=ready.bodyMode;
        bodyReady=ready.bodyReady===true;
        presets = ready.presets;
        configureModels();
        reviewBuild='';
        if(catalogue.length&&ready.notesEnabled){
            try{
                const notes=await post('wardrobeNotes',{op:'read'});
                if(notes.ok){
                    stars={...notes.stars};reviews={...notes.reviews};reviewBuild=notes.build;
                }
            }catch(error){console.warn('Local wardrobe notes unavailable',error)}
        }
        spawns = ready.spawns;
        await loadSlots();
    });
}
function openPedMenu(data){
    if(busy){setTimeout(()=>openPedMenu(data),100);return;}
    if(pedMenuId)return;
    run(async()=>{
        pedMenuId=data.id;
        readyEntry=destination=undefined;
        selected=active=data.row.slot;
        rows=new Map([[selected,data.row]]);
        rules=data.rules;
        $('back').textContent='Cancel';
        $('app').hidden=false;
        try{await openEditor(selected)}
        catch(error){
            await scene('pedCancel');
            hidePedMenu();
            throw error;
        }
    });
}
function returnToSlots(){
    if(busy){setTimeout(returnToSlots,100);return;}
    readyEntry=destination=editing=selected=active=previewed=targetPreset=originalDraft=comparison=drag=undefined;
    rows.clear();
    past=[];future=[];wear={};angle=0;
    if(update)cancelAnimationFrame(update);
    update=0;
    resetPedFilters();
    form.reset();
    $('backToSlots').disabled=false;
    $('zoom').value=1;
    $('light').value=2.4;
    show('loading');
    start();
}
window.addEventListener('message',event=>{
    if(event.data?.type==='jdmWearProgress' && busy && !$('app').hidden){
        const {index,total,slot}=event.data;
        const line=(event.data.verb||'Applying')+' '+slot+' ('+index+' of '+total+')…';
        if(!$('editor').hidden){
            $('previewStatus').textContent=line;
            if(!$('wearing').hidden&&event.data.verb)$('layers').textContent=line;
        }
        else status(line);
    }
    if(event.data?.type==='jdmPedMenu')openPedMenu(event.data);
    if(event.data?.type==='jdmReturnToSlots' && $('app').hidden)returnToSlots();
});
start();
let hintTimer;
window.addEventListener('message', ({data}) => {
    if (data?.type !== 'creatorHint') return;
    let hint = document.getElementById('creatorHint');
    if (!hint) {
        hint = document.createElement('div');
        hint.id = 'creatorHint';
        hint.setAttribute('role','status');
        document.body.appendChild(hint);
    }
    hint.textContent = data.message;
    clearTimeout(hintTimer);
    hintTimer = setTimeout(() => hint.remove(), 4500);
});
