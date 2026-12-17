'use strict';

const $ = id => document.getElementById(id);
const form = $('characterForm');
let rows = new Map();
let active;
let selected;
let editing;
let presets = [];
let spawns = [];
let originalGroup, wardrobeUnavailable, preserveWear;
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
    $('groups').replaceChildren(...Object.keys(regions).map(name=>control(name,group===name,()=>{
        group=name;grid.scrollTop=0;drawBody();setFrame(cameraFor(name));
    })));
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
    Accessories: ['Hats','Helmets','Masks','Glasses','Headphones','Necklaces','Watches','Bracelets','Rings','Gloves','Bags','Earrings']
};
const values = obj => Object.values(obj || {});
const model = id => presets.find(item => item.id === id);
const piece = id => catalogue.find(item => item.id === id);
const allowed = item => !rules.disabled[item.id] && !rules.disabled[item.group];

let destination;
let readyEntry;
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
    for (const id of ['loading', 'picker', 'editor', 'spawn']) $(id).hidden = id !== view;
    $('app').classList.toggle('roster',view==='picker');
    if (view !== 'picker') $('app').classList.remove('roster-covering');
    $('app').classList.toggle('studio', view === 'editor');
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
    return post('characterScene', {action, ...fields});
}

async function run(action) {
    if (busy) return;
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
    if(!row?.preset || row.archived){
        $('app').classList.add('roster-covering');
        $('slotCount').textContent=rows.size+' / 5 used';
        await scene('close');
        status(row && !row.archived?'Choose an appearance to preview this character.':'');
        return;
    }
    $('app').classList.add('roster-covering');
    $('slotCount').textContent=rows.size+' / 5 used · Citizen '+row.citizen_id;
    status('Loading character…');
    const result=await scene('preview',{preset:row.preset,body:row.body,wear:row.wear,frame:'body',reposition:true});
    originalGroup=result.originalGroup || originalGroup;
    if(result.ok) $('app').classList.remove('roster-covering');
    else await scene('close');
    status(result.ok?'':result.error || 'Preview unavailable. You can still edit this character.');
}

async function picker() {
    $('app').classList.add('roster-covering');
    show('picker');
    $('slotCount').textContent = rows.size + ' / 5 used';
    $('slotGrid').replaceChildren();
    for (let slot = 1; slot <= 5; slot++) {
        const row = rows.get(slot);
        const card = document.createElement('button');
        card.type = 'button';
        card.className = 'slot' + (row ? '' : ' empty');
        card.dataset.slot = slot;
        card.append(span('slot-meta', slot === active ? 'Slot ' + slot + ' · Last used' : 'Slot ' + slot));
        card.disabled = Boolean(row?.archived);
        card.append(span('slot-symbol', row ? (row.archived ? 'Archived' : model(row.preset)?.label || 'Choose look') : '+'));
        if (row?.description) card.append(span('slot-meta',row.description));
        if (row?.created) card.append(span('slot-meta',new Date(row.created*1000).toLocaleDateString()));
        if (row) card.append(span('slot-meta', 'Citizen ID ' + row.citizen_id));
        card.append(span('slot-name', row ? row.first_name + ' ' + row.last_name : 'Create character'));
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
    Looks:'M4 3h16v18l-8-5-8 5Z'
};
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
let savedLooks=[];
let past=[], future=[], originalDraft, comparison;
const snapshot=()=>({id:targetPreset,wear:{...wear},body:body.slice()});
const locked=()=>$('editor').classList.contains('readonly');
const same=(a,b)=>a.id===b.id && String(a.body)===String(b.body) && JSON.stringify(a.wear)===JSON.stringify(b.wear);
$('saveLook').onclick=()=>{
    const name=$('lookName').value.trim();
    if(!name||locked()||busy||!previewed||comparison||savedLooks.length>=5)return;
    savedLooks.push({name,id:targetPreset,wear:{...wear}});
    $('lookName').value=''; renderStudio();
};
function renderLooks(){
    $('lookCount').textContent=savedLooks.length+' / 5';
    $('saveLook').disabled=savedLooks.length>=5||!!comparison||!previewed;
    $('looksList').replaceChildren(...savedLooks.map((look,index)=>{
        const row=document.createElement('div');row.className='lookLine';
        const use=control(look.name,false,()=>{if(!comparison&&!locked())run(()=>changeLook(look.id,look.wear||{}))});
        const del=control('×',false,()=>{if(!comparison&&!locked()){savedLooks.splice(index,1);renderStudio()}});
        del.setAttribute('aria-label','Remove '+look.name);row.append(use,del);return row;
    }));
}
function renderStudio(){
    renderLooks();
    const choices=listChoices(), models=category==='Appearance';
    const groups=sections[category].filter(k=>choices.some(i=>i.group===k));
    if(!groups.includes(group)) group=groups[0];
    $('identityPanel').hidden=!models;
    $('sections').replaceChildren(...Object.keys(sections).filter(key=>key==='Body'?bodyReady:key==='Appearance'||(!wardrobeUnavailable &&
        catalogue.some(i=>allowed(i)&&sections[key].includes(i.group)))).map(key=>{
        const b=control(key==='Hair & style'?'Hair':key==='Appearance'?'Character':key,category===key,()=>selectSection(key));
        b.prepend(symbol(key));return b;
    }));
    $('choices').textContent=category;
    const sculpt=category==='Body';
    $('filter').hidden=sculpt;
    $('presetGrid').classList.toggle('sculpt',sculpt);
    $('random').textContent='Shuffle';
    if(sculpt)drawBody();
    else renderCatalogue(choices,models,groups);
    const current=model(targetPreset);
    $('look').textContent=current.group+' / '+current.label;
    $('equipped').replaceChildren(...values(wear).map(id=>{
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
function renderCatalogue(choices,models,groups){
    const oldLeft=$('groups').scrollLeft;
    $('groups').replaceChildren(...groups.map(k=>{
        const b=control(k,group===k,()=>{
            group=k;$('filter').value='';$('presetGrid').scrollTop=0;
            renderStudio();if(!models)setFrame(cameraFor(k));
        });
        b.append(span('total',choices.filter(i=>i.group===k).length));
        return b;
    }));
    $('groups').scrollLeft=oldLeft;
    const query=$('filter').value.trim().toLowerCase();
    const available=choices.filter(i=>query?[i.label,i.group,i.id].join(' ').toLowerCase().includes(query):i.group===group);
    const cards=available.map((item,index)=>{
        const selected=models?targetPreset===item.id:wear[item.slot]===item.id;
        const b=control('',selected,()=>{if(!models)setFrame(cameraFor(item.group));tryItem(item)});
        const [name,colour]=item.label.split(' · ');
        const art=span('art','');
        const key=Object.keys(colours).find(c=>(colour||name).toLowerCase().includes(c));
        if(key)art.style.color=colours[key];
        art.append(symbol(icons[item.slot]?item.slot:category));
        art.append(span('badge',selected?(previewed?'ON NOW':'TRYING'):String(index+1).padStart(2,'0')));
        b.append(art,span('caption',name),span('variant',colour||item.group));
        b.title=item.label;
        b.disabled=!!comparison;
        return b;
    });
    $('presetGrid').replaceChildren(...cards);
    if(!cards.length)$('presetGrid').textContent='No matches for this model.';
    $('count').textContent=available.length+' choices';
    $('random').disabled=!available.length||!!comparison;
    $('random').onclick=()=>{
        const options=available.filter(i=>i.id!==targetPreset && wear[i.slot]!==i.id);
        if(!busy&&options.length)tryItem(options[Math.floor(Math.random()*options.length)]);
    };
}
async function changeLook(id,next,track=true,nextBody=body){
    if(locked())return false;
    const previous=snapshot(), valid=!!previewed;
    body=nextBody.slice();
    const result=await previewPreset(id,{...next});
    if(!previewed)body=previous.body;
    if(result?.stopRetry)return false;
    if(result?.unchanged && previous.id===id && valid){
        wear=previous.wear;
        previewed=previous.id;
        renderStudio();
        return false;
    }
    if(!previewed){
        const why=$('previewStatus').textContent;
        if(valid){
            if ((await previewPreset(previous.id,previous.wear))?.stopRetry) return false;
            if(previewed){
                $('previewStatus').textContent=why+' Previous look restored.';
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
        if(await changeLook(target.id,target.wear,false,target.body)){to.push(prev);from.pop();renderStudio();}
    });
}
$('undo').onclick=()=>stepHistory(past,future);
$('redo').onclick=()=>stepHistory(future,past);
$('compare').onclick=()=>run(async()=>{
    const before=snapshot(),target=comparison||originalDraft;
    if(await changeLook(target.id,target.wear,false,target.body)){comparison=comparison?null:before;renderStudio();}
});
$('filter').oninput=()=>{renderStudio();$('presetGrid').scrollTop=0};
$('groups').onwheel=e=>{e.preventDefault();$('groups').scrollLeft+=e.deltaY};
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
area.onpointerdown=e=>{if(!busy){drag=e.clientX;area.setPointerCapture(e.pointerId)}};
area.onlostpointercapture=()=>{drag=undefined};
area.onpointermove=e=>{
    if(drag===undefined||busy||activeRange)return;
    angle+=(e.clientX-drag)*.42;drag=e.clientX;
    if(!update)update=requestAnimationFrame(()=>{update=0;void scene('camera',{angle})});
};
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
    category = key; $('filter').value=''; $('presetGrid').scrollTop=0;
    group = key === 'Appearance' ? model(targetPreset).group : undefined;
    renderStudio();
    setFrame(cameraFor(group));
}

function tryItem(item) {
    if (comparison||locked())return;
    run(async()=>{
        let next = {...wear};
        if (item.model) {
            next = {...rules.defaults?.[item.id]};
        } else if (next[item.slot]===item.id) delete next[item.slot];
        else next[item.slot] = item.id;
        await changeLook(item.model ? item.id : targetPreset,next);
    });
}

async function previewDefault(id, message) {
    await previewPreset(id, {});
    if (previewed) $('previewStatus').textContent = message+' Default outfit loaded. You can finish or keep editing.';
}

async function previewPreset(id,next,reposition=false) {
    const switchingModel = reposition || !previewed || previewed !== id;
    if (switchingModel) setPreviewCover(true, 'Preparing character…');
    targetPreset = id;
    wear = next;
    previewed = undefined;
    renderStudio();
    $('previewStatus').textContent = 'Applying look…';
    const result = await scene('preview',{preset:id,wear,body,frame,reposition});
    bodyControls=result.bodyControls;
    originalGroup = result.originalGroup || originalGroup;
    if (result.unavailable) {
        wardrobeUnavailable = result.error;
        category = 'Appearance';
        group = model(id).group;
        wear = {};
        const fallback = await scene('preview',{preset:id,wear,body,frame});
        previewed = fallback.ok ? id : undefined;
        setPreviewCover(!fallback.ok, fallback.error || 'Preparing character…');
        $('previewStatus').textContent = fallback.ok ? wardrobeUnavailable : fallback.error;
        renderStudio();
        return;
    }
    previewed = result.ok ? id : undefined;
    setPreviewCover(!result.ok, result.error || 'Preparing character…');
    $('previewStatus').textContent = result.ok ? result.warning || wardrobeUnavailable || '' : result.error || 'Choose another option to retry.';
    renderStudio();
    return result;
}

async function openEditor(slot) {
    editing = slot;past=[];future=[];comparison=null;originalDraft=null;angle=0;$('filter').value='';
    previewed = undefined;
    const row = rows.get(slot);
    body=bodyOf(row);
    savedLooks=values(row?.looks).slice(); $('looksPanel').open=false;$('lookName').value='';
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
    targetPreset = row?.preset || presets.find(allowed).id;
    group = model(targetPreset).group;
    frame = 'body';
    const initial = {...(row?.preset ? row.wear : rules.defaults?.[targetPreset])};
    for (const [slot,id] of Object.entries(initial)) {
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

function selectSpawn(id) {
    destination = id;
    for (const card of $('spawnGrid').children) {
        card.setAttribute('aria-pressed', String(card.dataset.destination === id));
    }
}

function openSpawn() {
    const row = rows.get(selected);
    $('spawnCharacter').textContent = row.first_name + ' ' + row.last_name;
    $('nativeOption').hidden = !originalGroup || model(row.preset)?.group !== originalGroup;
    $('nativeBody').checked = false;
    $('defaultOnly').checked=false;
    $('defaultOnly').disabled=false;
    $('defaultOption').hidden=!values(row.wear).length;
     $('nativeBody').disabled = false;
    $('spawnGrid').replaceChildren();
    for (const spawn of spawns) {
        const card = document.createElement('button');
        card.type = 'button';
        card.className = 'slot spawn-card';
        card.dataset.destination = spawn.id;
        card.append(span('slot-meta', spawn.detail), span('slot-name', spawn.label));
        card.addEventListener('click', () => {
            if (!busy && !readyEntry) selectSpawn(spawn.id);
        });
        $('spawnGrid').append(card);
    }
    selectSpawn(destination ?? spawns[0].id);
    show('spawn');
}

$('back').addEventListener('click', () => run(async () => {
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
function markFrame() {
    for (const button of $('frames').children) button.setAttribute('aria-pressed',String(button.dataset.frame===frame));
}
function setFrame(value) {
    frame = value;
    markFrame();
    void scene('camera',{frame});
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
const identify=c=>hintFor(c)?hintFor(c)[1]+" (tentative)":c.known?measures[c.known.index-1]+(c.known.side===2?' (-)':' (+)'):'Unmapped';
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
    $('partReport').value=data.report||'Outfit data unavailable.';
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
        const staged = await scene('stage', {...prepared,defaultOnly:$('defaultOnly').checked,original:!$('nativeOption').hidden && $('nativeBody').checked});
        if (!staged.ok) throw new Error(staged.error || 'Could not load that spawn.');
        readyEntry = prepared.ticket;
        $('defaultOnly').disabled=true;
        $('nativeBody').disabled = true;
        $('backToSlots').disabled = true;
    }
    const result = await request('enter', {slot: selected, ticket: readyEntry});
    if (!result.ok) {
        // A confirmed rejection allows another choice. A missing reply may have committed, so retry its ticket.
        if (result.retry !== true) {
            readyEntry = undefined;
            $('defaultOnly').disabled=false;
            $('nativeBody').disabled = false;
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
        if (saved?.preset && (!rules.editing || (saved.preset === previewed && String(bodyOf(saved))===String(body) && JSON.stringify(values(saved.looks))===JSON.stringify(savedLooks) && saved.description === $('description').value.trim() && JSON.stringify(saved.wear) === JSON.stringify(storedWear)))) {
            await scene('close');
            selected = editing;
            openSpawn();
            return;
        }
        const fields = {body:bodyReady?body:undefined,looks:savedLooks,preset: previewed,slot:editing,wear:storedWear,description:$('description').value.trim(),revision:saved?.revision || 0};
        const existing = rows.has(editing);
        if (!existing) {
            fields.first_name = form.elements.first_name.value.trim();
            fields.last_name = form.elements.last_name.value.trim();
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
        originalGroup = ready.originalGroup;
        presets = ready.presets;
        spawns = ready.spawns;
        await loadSlots();
    });
}
function returnToSlots(){
    if(busy){setTimeout(returnToSlots,100);return;}
    readyEntry=destination=editing=selected=active=previewed=targetPreset=originalDraft=comparison=drag=undefined;
    rows.clear();
    savedLooks=[];past=[];future=[];wear={};angle=0;
    if(update)cancelAnimationFrame(update);
    update=0;
    form.reset();
    $('nativeBody').disabled=false;
    $('backToSlots').disabled=false;
    $('zoom').value=1;
    $('light').value=2.4;
    show('loading');
    start();
}
window.addEventListener('message',event=>{
    if(event.data?.type==='jdmWearProgress' && busy && !$('app').hidden){
        const {index,total,slot}=event.data;
        const line='Applying '+slot+' ('+index+' of '+total+')…';
        if(!$('editor').hidden) $('previewStatus').textContent=line;
        else status(line);
    }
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

