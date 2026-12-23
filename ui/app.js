'use strict';

const $ = id => document.getElementById(id);
const form = $('characterForm');
let rows = new Map();
let active;
let selected;
let editing;
let presets = [];
let spawns = [], destinations = [];
const combined=()=>options.spawnSelector&&options.combinedSelector;
function layoutPicker(){
    const joint=!!combined();
    $('app').classList.toggle('joint',joint);
    if(joint)$('entryFooter').before($('spawn'));
    else $('status').before($('spawn'));
    $('spawn').hidden=!joint;
    $('continue').firstChild.textContent=joint||!options.spawnSelector?'Enter city ':'Choose spawn ';
}
let options={maxCharacters:5,categories:{}};
function configureInterface(settings){
    options=settings;
    const root=document.documentElement;
    root.toggleAttribute('data-debug',options.debug===true);
    if(/^#[a-f0-9]{6}$/i.test(options.accent))root.style.setProperty('--bm-accent',options.accent);
    root.style.setProperty('--bm-background',/^#[a-f0-9]{6}$/i.test(options.background)?options.background:'#101115');
    for(const label of document.querySelectorAll('[data-server]'))label.textContent=options.serverName;
    const brand=document.querySelector('.entryBrand');
    if(brand){
        brand.querySelector('img')?.remove();
        const file=options.serverLogo;
        if(typeof file==='string'&&/^[a-zA-Z0-9_-]+\.(png|jpe?g|webp)$/.test(file)){
            const logo=new Image();
            logo.alt='';
            logo.hidden=true;
            logo.onload=()=>{logo.hidden=false};
            logo.onerror=()=>logo.remove();
            brand.prepend(logo);
            logo.src='../logo/'+file;
        }
    }
    $('description').parentElement.hidden=!options.showDescription;
    $('characterBio').hidden=!options.showDescription;
    $('editAppearance').hidden=!options.allowReEdit;
    layoutPicker();
    $('slotGrid').style.setProperty('--rows',Math.min(options.maxCharacters,5));
}

let underwearRemovable=true;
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
    BM.draft();
    queuedBody=body.slice();
    $('applyBody').textContent=rows.get(editing)?.preset===previewed?'Apply body changes':'Finish to save this body';
    if($('outfitSave').textContent===creatorLocale.translate('Body saved'))outfitStatus();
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
    const visible=regions[group].filter(n=>BM.visible(n));
    grid.replaceChildren(...visible.map(n=>{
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
    const savedModel=rows.get(editing)?.preset===previewed&&!!previewed;
    $('applyBody').textContent=savedModel?'Apply body changes':'Finish to save this body';
    $('applyBody').disabled=!savedModel||!!comparison||locked();
    $('count').textContent=visible.length+' available here';
    $('random').textContent='Reset body';
    $('random').disabled=!!comparison||!previewed||locked();
    $('random').onclick=()=>{
        if(busy||comparison||locked())return;
        const before=snapshot();body=bodyOf();rememberBody(before);updateBody();renderStudio();
    };
}
const underwearGroups=['Bras','Briefs'];
const onePieceGroups=['Dresses','Mini dresses','One-pieces'];
const sections = {
    Outfits:['Work'],
    Appearance: ['Women','Men'],
    Body: [],
    'Hair & style': ['Hair','Hair colour','Facial hair','Beard colour','Brows','Chest hair'],
    Details: ['Makeup','Nails','Tattoos'],
    Clothing: ['Bras','Tank tops','Tops','Shirts','Sweatshirts','Hoodies','Jackets','Vests',...onePieceGroups,'Briefs','Leggings','Trousers','Shorts','Skirts','Socks','Shoes'],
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
// Saved NPC pieces participate in slot checks without becoming purchasable shop entries.
let savedPieces={},fastLoad=false,resetLook;
const piece=id=>byId(catalogue,id) || (Object.hasOwn(savedPieces,id)?savedPieces[id]:undefined);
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
    if(view==='picker'&&combined())$('spawn').hidden=false;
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

function wallKey(row){return String(row.citizen_id)+'/'+String(row.revision||0)+'/'+row.preset}
async function selectSlot(slot) {
    $('app').classList.remove('room-live');
    selected = slot;
    for (const card of $('slotGrid').children) card.setAttribute('aria-pressed', String(Number(card.dataset.slot) === slot));
    $('removeSlot').disabled = !rows.has(slot) || rows.get(slot).archived;
    $('continue').disabled = $('removeSlot').disabled;
    $('editAppearance').disabled = !options.allowReEdit || $('removeSlot').disabled;
    if(!options.allowReEdit&&!rows.get(slot)?.preset)$('continue').disabled=true;
    const editLabel=!rules.editing && rows.get(slot)?.preset ? 'Preview character' : 'Edit appearance';
    $('editAppearance').title=editLabel;
    $('editAppearance').setAttribute('aria-label',editLabel);
    const row=rows.get(slot);
    const valid=row&&!row.archived;
    if(combined()){
        drawSpawn(valid?row:null);
        if(valid&&row.preset&&!destination)$('continue').disabled=true;
        $('continue').firstChild.textContent=valid&&!row.preset?'Choose an appearance ':'Enter city ';
    }
    $('citizenLabel').textContent=valid?'CITIZEN ID  /  '+row.citizen_id:'';
    $('characterName').textContent=valid?row.first_name+' '+row.last_name:'';
    $('characterBio').textContent=valid?row.description||'':'';
    $('characterBio').title=$('characterBio').textContent;
    $('characterStats').hidden=!valid;
    const money=value=>'$'+(Number.isFinite(value)?value:0).toLocaleString('en-US');
    const label=(value,fallback)=>typeof value==='string'&&value.trim()||fallback;
    $('characterBank').textContent=money(row?.bank);
    $('characterCash').textContent=money(row?.cash);
    $('characterJob').textContent=label(row?.job,'Unemployed');
    $('characterGang').textContent=label(row?.gang,'Not affiliated');
    $('app').classList.add('roster-covering');
    if(!valid||!row.preset){
        $('rosterFallback').textContent=valid?'Choose an appearance':rows.size<options.maxCharacters?'Choose an empty slot':'No active characters';
        await scene('close');
        return;
    }
    $('rosterFallback').textContent='';
    const lineup=[...rows.values()].filter(r=>r.preset&&!r.archived).sort((a,b)=>a.slot-b.slot)
        .map(r=>({key:wallKey(r),preset:r.preset,body:r.body}));
    const result=await scene('preview',{lineup,wallKey:wallKey(row),preset:row.preset,outfit:row.outfit,citizen_id:row.citizen_id,revision:row.revision,body:row.body,hair:row.hair,styles:row.styles,wear:row.wear,frame:'body',reposition:true,roster:true});
    $('app').classList.remove('room-live');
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

    $('slotGrid').classList.toggle('manySlots',options.maxCharacters>5);
    $('slotGrid').replaceChildren();
    const slots=Array.from({length:options.maxCharacters},(_,i)=>i+1);
    const available=slots.find(slot=>!rows.has(slot));
    const visible=slots.filter(slot=>rows.has(slot));
    if(available)visible.push(available);
    for (const slot of visible) {
        const row = rows.get(slot);
        const card = document.createElement('button');
        card.type = 'button';
        card.className='arrivalCard'+(row?'':' vacant');
        card.dataset.slot=slot;
        card.disabled=Boolean(row?.archived&&!rules.permanentDelete);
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
        const initials=row?[row.first_name,row.last_name].map(s=>Array.from(s||'')[0]||'').join('').toUpperCase():'+';
        card.setAttribute('aria-label',name+(row?.archived?' (archived)':''));
        card.append(span('arrivalNumber',initials),info,icon);
        if(row?.archived && rules.permanentDelete){
            card.classList.add('archivedSlot');
            card.title='Delete archived character '+name;
            card.setAttribute('aria-label',card.title);
            const bin=span('archiveBin','');
            bin.append($('removeSlot').querySelector('svg').cloneNode(true));
            card.append(bin);
        }
        card.addEventListener('click', () => {
            if (busy) return;
            if (row?.archived) return confirmRemoval(row);
            if (row && selected===slot && !$('app').classList.contains('roster-covering'))return;
            if (row) run(()=>selectSlot(slot));
            else run(() => openEditor(slot));
        });
        $('slotGrid').append(card);

    }
    await selectSlot(selected);
    $('slotGrid').querySelector('[aria-pressed=true]')?.scrollIntoView({block:'nearest'});
}

async function loadSlots(preferred, toSpawn = false) {
    $('loading').querySelector('h1').textContent='Loading characters';
    show('loading');
    $('retry').hidden = true;
    for (let attempt = 0; attempt < 15; attempt++) {
        const result = await request('open');
        if (result.ok) {
            rows = new Map((Array.isArray(result.rows) ? result.rows : Object.values(result.rows || {})).map(row => [row.slot, row]));
            rules = result.rules;
            configureModels();
            active = result.active;
            if (!rows.has(active)||rows.get(active)?.archived) active = undefined;
            selected = preferred ?? active ?? [...rows.values()].find(row=>!row.archived)?.slot;
            if (toSpawn && rows.has(selected)) await openSpawn();
            else if (rows.size) await picker();
            else await openEditor(1);
            // Allow the final preview or the empty-account editor to paint before releasing the join screen.
            requestAnimationFrame(()=>requestAnimationFrame(()=>{
                if (!$('app').hidden && $('loading').hidden) post('arrivalReady',{}).catch(()=>{});
            }));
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

let unavailableCosmetics={};
// Officer IDs are portrait keys only. Never send them as preview models.
function outfitSex(){
    const group=model(targetPreset)?.group;
    return group==='Men'?1:group==='Women'?2:0;
}
function workOutfits(){
    const sex=outfitSex();
    if(!sex||!catalogue.length||wardrobeUnavailable)return [];
    return values(rules.uniforms).filter(u=>u.sex===sex).map((u,n)=>({
        group:'Work',id:'uniform-'+sex+'-'+n,sex,parts:values(u.parts).map(piece),
        portrait:sex===1?'npc-6c2387a40935ebee':'npc-8c80750d8e0785fb',label:u.label,kind:'Apply uniform'
    })).filter(u=>u.parts.length&&u.parts.every(i=>i&&allowed(i)&&(!i.sex||i.sex===sex)));
}
function uniformBadge(){
    if(category!=='Outfits'||locked())return;
    const sex=outfitSex();
    return catalogue.find(i=>i.uniform==='police'&&i.sex===sex&&i.slot==='Badge'&&allowed(i)
        &&(wear.Badge===i.id||piece(wear.Shirts)?.uniform==='police'));
}
$('uniformBadge').onclick=()=>{
    const badge=uniformBadge();
    if(badge&&!busy&&previewed===targetPreset)tryItem(badge);
};
function tryUniform(set){
    if(busy||comparison||locked()||previewed!==targetPreset||
        set.sex!==outfitSex()||!set.parts.every(allowed))return;
    const next={...wear};
    for(const [key,id] of Object.entries(next)){
        const item=piece(id);
        if(item&&['Base','Tank','Mid','Outer','Bottoms','Leggings','Dress','Shoes','Badge'].includes(wearKey(item)))delete next[key];
    }
    // Keep outer layers off even when the underlying model wears a jacket by default.
    for(const code of ['B82D0DBA','70D4BE6A','690FFEE0','E06D30CE','485EE834','AC641C9A',
        'E067789F','908852AF','1FA32872','AC82AD6B','596DBAB8'])next['off:'+code]='off';
    for(const part of set.parts){
        delete next['off:'+part.nativeSlot];
        next[part.slot]=part.id;
    }
    run(()=>changeLook(targetPreset,next,true,body,set));
}
// Old servers may send the retired Quick Select entries without savedOnly.
const retiredPreset=/^(?:man|woman)-(?:casual|weekend|evening|sport|street|trail|yoga|club|local|golf|city)$/;
const selectableModel=item=>!item.savedOnly && !retiredPreset.test(item.id) && allowed(item) && !(item.starterBody && rules.disabled[item.portrait]);
function listChoices() {
    if(category==='Outfits')return workOutfits();
    if (category === 'Appearance') return presets.filter(selectableModel);
    const sex = model(targetPreset).group === 'Men' ? 1 : 2;
    return catalogue.filter(item => (sex!==2 || !['Chest hair','Beard colour'].includes(item.group)) && BM.show(item) && !item.uniform && sections[category].includes(item.group) && !unavailableCosmetics[item.id] && allowed(item) && (!item.sex || item.sex === sex))
        .map(i=>i.slot==='Tank'?{...i,group:'Tank tops'}:i);
}

const icons = {
    Dresses:'M9 3Q12 8 15 3L18 5L15 10L20 21H4L9 10L6 5ZM9 10H15',
    'Mini dresses':'M9 3Q12 8 15 3L18 5L15 10L19 17H5L9 10L6 5ZM9 10H15',
    'One-pieces':'M9 3Q12 8 15 3L18 5L16 10L18 21H14L12 13L10 21H6L8 10L6 5ZM8 10H16',
    Bras:'M4 10V3H6L8 10M20 10V3H18L16 10M2 10Q8 8 12 14Q16 8 22 10Q22 20 12 17Q2 20 2 10Z',
    Briefs:'M3 5H21L20 12Q15 13 14 19H10Q9 13 4 12ZM4 9H20',
    Outfits:'M8 3H5L2 8L5 10L6 8V21H18V8L19 10L22 8L19 3H16L12 7ZM12 7V21M14 10H17V13L15.5 14L14 13Z',
    Work:'M3 7H21V20H3ZM8 7V4H16V7M3 11L12 14L21 11M12 12V16',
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
const categoryIcon=key=>({Women:'Appearance',Men:'Appearance','Tank tops':'Clothing',Tops:'Clothing',Trousers:'bottom',Glasses:'Accessories',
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
const wornGroups={
    Bra:'Bras',Underwear:'Briefs','Tank top':'Tank tops','T-shirt':'Tops',Shirt:'Shirts',
    Hoodie:'Hoodies',Sweatshirt:'Sweatshirts',Coat:'Jackets',Jacket:'Jackets',Vest:'Vests',Gilet:'Vests',
    Dress:'Dresses',Bodysuit:'One-pieces',Swimsuit:'One-pieces','Full outfit':'One-pieces',Costume:'One-pieces',
    Leggings:'Leggings',Trousers:'Trousers',Shorts:'Shorts',Skirt:'Skirts',Socks:'Socks',Shoes:'Shoes',Boots:'Shoes'
};
function wornLayer(row){
    const item=piece(row.id);
    const k=item?.slot==='Tank'?'Tank tops':sections.Clothing.includes(item?.group)?item.group:wornGroups[row.kind];
    if(!k)return {rank:99};
    return clothingInfo(k);
}
function linkLayers(nodes){
    nodes.forEach((el,i)=>{
        const key=el.dataset.layer;
        if(!key)return;
        el.classList.toggle('layerStart',nodes[i-1]?.dataset.layer!==key);
        el.classList.toggle('layerEnd',nodes[i+1]?.dataset.layer!==key);
    });
}
function updateWearing(){
    const serial=++wearingSerial;
    clearTimeout(wearingTimer);
    const panel=$('wearing');
    const ink=!!rules?.retail?.ink;
    panel.querySelector('header strong').textContent=ink?'Applied tattoos':'Wearing';
    panel.setAttribute('aria-label',ink?'Applied tattoos':'Wearing');
    panel.hidden=!ink&&!['Clothing','Accessories','Outfits'].includes(category)||locked()||!catalogue.length;
    if(panel.hidden)return;
    $('layerBody').hidden=wearingFolded;
    $('foldWearing').textContent=wearingFolded?'+':'−';
    $('foldWearing').setAttribute('aria-expanded',String(!wearingFolded));
    $('layerUndo').disabled=!past.length||!!comparison;
    if(wearingFolded)return;
    if(ink)return BM.appliedTattoos();
    $('clearLayers').disabled=true;
    $('layers').inert=true;
    if(!previewed||previewed!==targetPreset){
        $('layerCount').textContent='…';
        $('layers').replaceChildren();
        return;
    }
    const id=targetPreset;
    async function read(){
        if(serial!==wearingSerial||$('editor').hidden)return;
        try{
            const result=await scene('wearing',{preset:id});
            if(serial!==wearingSerial)return;
            if(!result.ok)throw Error();
            const rows=values(result.layers);
            const rank=row=>wornLayer(row).rank;
            const known=rows.filter(r=>r.kind).sort((a,b)=>rank(a)-rank(b)||a.kind.localeCompare(b.kind));
            const unknown=rows.filter(r=>!r.kind);
            const removable=known.filter(r=>r.removable);
            $('layerCount').textContent=known.length;
            const list=$('layers'),scroll=list.scrollTop;
            const lines=known.map(row=>{
                const line=document.createElement('div');
                line.className='layerRow';
                const text=span('layerText','');
                const {tag,prefix}=wornLayer(row);
                const kind=span('layerKind',row.kind);
                if(tag){
                    line.dataset.layer=tag;
                    kind.prepend(span('wornPrefix',prefix+': '));
                }
                text.append(kind,span('layerName',row.label||'Original outfit'));
                text.title=(row.label||row.kind)+(options.debug?' / '+row.id:'');
                const remove=control('×',false,()=>removeLayers([row]));
                remove.disabled=!!comparison||!row.removable;
                remove.title=remove.disabled?'Protected or unavailable':'Remove '+row.kind;
                remove.setAttribute('aria-label',remove.title);
                line.append(text,remove);
                return line;
            });
            linkLayers(lines);
            list.replaceChildren(...lines);
            if(!known.length)list.append(span('layerName',rows.length?'No recognised garments':'Waiting for outfit…'));
            list.inert=false;
            list.scrollTop=scroll;
            $('unmapped').hidden=!options.debug||!unknown.length;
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
$('reloadModel').onclick=()=>{
    if(busy||comparison||pedMenuId||!previewed||locked()||rules.retail)return;
    run(async()=>{
        const old=snapshot();
        setPreviewCover(true,'Reloading character model…');
        try{
            const result=await scene('preview',{preset:old.id,wear:old.wear,body:old.body,
                hair:old.hair,styles:old.styles,frame,reloadModel:true});
            if(result.ok){
                hairProfile=result.hair||old.hair;
                nativeStyles=result.styles||old.styles;
                bodyControls=result.bodyControls;
            }else previewed=undefined;
            $('previewStatus').textContent=result.ok?(result.warning||'Model reloaded.'):result.error||'Reopen the character preview.';
            renderStudio();
        }finally{setPreviewCover(false)}
    });
};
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
    // Save the latest position at redraw time, including scrolling during a pending preview.
    const positions=Array.from(document.querySelectorAll('#editor .drawer,#presetGrid,#sections,#categoryRail,#groups,#layers'),
        el=>[el,el.scrollTop,el.scrollLeft]);
    const section=$('categoryRail').dataset.section;
    drawStudio();
    for(const [el,top,left] of positions){
        if(section!==category && (el.id==='categoryRail'||el.id==='groups'))continue;
        if(el.scrollTop!==top)el.scrollTop=top;
        if(el.scrollLeft!==left)el.scrollLeft=left;
    }
}
function clothingInfo(k){
    const female=model(targetPreset).group==='Women';
    const layers={
        Bras:[1,'Bra / bikini top'], 'Tank tops':[2,'Tank tops'],
        Tops:[3,'Tops, T-shirts & shirts'],Shirts:[3,'Tops, T-shirts & shirts'],
        Hoodies:[4,'Hoodies & sweatshirts'],Sweatshirts:[4,'Hoodies & sweatshirts'],
        Jackets:[5,'Jackets & vests'],Vests:[5,'Jackets & vests'],
        Briefs:[7,female?'Underwear & bikini bottoms':'Underwear'],Leggings:[8,'Leggings'],
        Socks:[10,'Socks · keeps shoes'],Shoes:[10,'Shoes · keeps socks']
    };
    if(onePieceGroups.includes(k)){
        const prefix=female?'Layers 2–4 & 9':'Layers 1–3 & 7';
        return {tag:'Full',rank:female?2:1,prefix,description:prefix+': '+k};
    }
    const [n,name]=layers[k]||[9,female?'Trousers, shorts & skirts':'Trousers & shorts'];
    const rank=female?n:n-(n>=7?2:1);
    const prefix='Layer '+rank;
    return {tag:'L'+rank,rank,prefix,description:prefix+': '+name};
}
function drawStudio(){
    positionGroups();
    $('pedFilters').hidden=category!=='Appearance'||locked();
    updateWearing();
    const choices=listChoices(), models=category==='Appearance'||category==='Outfits';
    const groups=sections[category].filter(k=>choices.some(i=>i.group===k));
    if(category!=='Body'&&!groups.includes(group)) group=groups[0];
    if(category==='Appearance'){
        const roles=new Set(choices.filter(i=>i.group===group).map(i=>i.kind||'Presets'));
        for(const opt of $('pedKind').options)opt.disabled=!!opt.value&&!roles.has(opt.value);
        if($('pedKind').selectedOptions[0]?.disabled)$('pedKind').value='';
    }
    $('applyBody').hidden=category!=='Body'||locked();
    $('identityPanel').hidden=category!=='Appearance'&&options.categories.Appearance!==false;
    $('uniformNote').hidden=category!=='Outfits';
    const badge=uniformBadge();
    $('uniformBadge').hidden=!badge;
    $('uniformBadge').disabled=!!comparison||!previewed;
    $('uniformBadge').textContent=badge&&wear.Badge===badge.id?'Remove badge':'Add badge';
    $('presetGrid').classList.toggle('uniforms',category==='Outfits');
    $('random').hidden=category==='Outfits';
    $('tintNote').hidden=category!=='Hair & style'||group!=='Hair colour';
    $('sections').replaceChildren(...Object.keys(sections).filter(key=>BM.tab(key)).filter(key=>options.categories[key]!==false).filter(key=>!rules.inventoryOnly||!['Clothing','Accessories','Outfits'].includes(key)).filter(key=>key==='Body'?bodyReady:key==='Outfits'?workOutfits().length>0:key==='Appearance'||(!wardrobeUnavailable &&
        catalogue.some(i=>BM.show(i)&&!i.uniform&&allowed(i)&&sections[key].includes(i.group)))).map(key=>{
        const b=control(rules.retail?.ink?'Tattoos':key==='Hair & style'?'Hair':key==='Appearance'?'Character':key,category===key,()=>selectSection(key));
        b.prepend(symbol(key));return b;
    }));
    $('choices').textContent=category==='Clothing'&&group?clothingInfo(group).description:category;
    if(rules.retail?.ink)$('choices').textContent='Tattoos';
    const sculpt=category==='Body';
    $('filter').hidden=sculpt||category==='Outfits';
    $('presetGrid').classList.toggle('sculpt',sculpt);
    $('random').textContent='Shuffle';
    if(sculpt){$('wearStyleLine').hidden=true;$('textureLine').hidden=true;$('wardrobeTools').hidden=$('fitBox').hidden=true;$('pages').hidden=true;drawBody()}
    else renderCatalogue(choices,models,groups);
    syncPedFilters();
    const current=model(targetPreset);
    $('look').textContent=current.group+' / '+current.label;
    $('saveCharacter').disabled=!previewed||!!comparison;
    $('saveCharacter').textContent=locked()?(options.spawnSelector?'Choose spawn →':'Enter city →'):'Finish →';
    $('undo').disabled=!past.length||!!comparison;
    $('redo').disabled=!future.length||!!comparison;
    $('compare').disabled=!comparison&&(!originalDraft||same(snapshot(),originalDraft));
    $('compare').textContent=comparison?'Return to edit':'Before';
    BM.bar();
    $('reloadModel').hidden=!options.debug||!!pedMenuId||!!rules.retail||locked()||category!=='Clothing'||!fastLoad;
    $('reloadModel').disabled=!previewed||!!comparison;
    $('reset').hidden=!catalogue.length||!!rules.retail;
    $('reset').disabled=!!comparison;
}
// Personal notes are separate from saved looks and the server's item rules.
const reported=new Set('F11C5D68 6BA65356 967D4685 7DE7F7D9 83380181 9406A31E 0300020B 4F319A6D E6AC4964 84593146 BC6F388F F183CFBF CD1606E4 0DED0891 1FAAAC0C 98A3197B FB25E303'.split(' '));
const extraChecks=new Set('9C36858F 37D61C5A 146DA4E6 61B23F6E D95E4621'.split(' '));
const fitLabels={fits:'Fits',missing:'Missing body',clips:'Clipping',unsure:'Unsure',clear:'Clear'};
let reviews={}, reviewBuild='', fitFocus='', labVisible=false;
const fitKey=id=>(model(targetPreset).group==='Men'?1:2)+':'+id+':0';
const family=item=>item.label.split(' · ')[0];
// Approximate colour families from catalogue swatches. Never change the item hash.
const shadeCache=new Map();
function shadeFor(item){
    if(rules?.retail?.ink)return BM.finish(item.id);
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
    if(models)return;
    const ink=!!rules.retail?.ink;
    $('shadePick').setAttribute('aria-label',ink?'Tattoo finish':'Colour family');
    const style=$('stylePick'), previous=style.value;
    const counts=new Map();
    for(const item of choices)if(item.group===group){
        const name=family(item);
        counts.set(name,(counts.get(name)||0)+1);
    }
    style.replaceChildren(new Option('All styles',''),...[...counts].sort(([a],[b])=>a.localeCompare(b)).map(([name,n])=>new Option(name+' ('+n+')',name)));
    if(counts.has(previous))style.value=previous;
    style.disabled=!!query;
    const shade=$('shadePick'),oldShade=shade.value;
    const shades=new Set(choices.filter(i=>style.disabled||i.group===group&&(!style.value||family(i)===style.value)).map(shadeFor));
    shade.replaceChildren(new Option('Colours',''),...[...shades].sort().map(s=>new Option(s,s)));
    if(ink){
        const finishes=['Outlines','Shaded','Coloured'];
        shade.replaceChildren(new Option('All finishes',''),...finishes.map(f=>new Option(f,f)));
        if(finishes.includes(oldShade))shade.value=oldShade;
    }else if(shades.has(oldShade))shade.value=oldShade;
    $('fitOpen').disabled=!reviewBuild;
    $('fitOpen').setAttribute('aria-pressed',String(labVisible));
    if(!labVisible)return;
    const pick=$('fitPiece'),equipped=values(wear).map(piece).filter(Boolean);
    pick.replaceChildren(...equipped.map(i=>new Option(i.label,i.id)));
    if(equipped.some(i=>i.id===fitFocus))pick.value=fitFocus;
    if(!equipped.length)pick.add(new Option('Choose a piece to review',''));
    const id=pick.value,note=ratingOf(id);
    const progress=choices.filter(i=>ratingOf(i.id)).length+' / '+choices.length+' rated in section';
    $('fitHint').textContent=(id?id+' · '+(fitLabels[note]||'Unrated')+' · ':'')+progress;
    const retry=$('repairTop');
    retry.hidden=!['top','Tank','Shirts','Hoodies','outer','Sweatshirts','Vests'].includes(piece(id)?.slot);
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
}
function wardrobeCard(item,button){
    const card=span('wardrobeCard','');
    card.append(button);
    const id=item.id,note=ratingOf(id);
    if(options.debug&&(note||reported.has(id)||extraChecks.has(id))){
        const tag=span('fitTag',fitLabels[note]||(reported.has(id)?'Reported':'Check'));
        tag.dataset.rating=note||'pending';
        button.firstElementChild.append(tag);
    }
    if(item.swatch){
        const dot=span('colourChip','');
        dot.style.backgroundColor=item.swatch;
        button.lastElementChild.prepend(dot);
    }
    button.title=(item.layer?item.layer+' layer / ':'')+item.label+(options.debug?' / '+id:'')+(options.debug&&reported.has(id)?' / Missing torso or arms reported':options.debug&&extraChecks.has(id)?' / Untested colourway':'');
    BM.cardButton(card,item);
    return card;
}
$('fitOpen').onclick=()=>{labVisible=!labVisible;renderStudio()};
$('fitPiece').onchange=()=>{fitFocus=$('fitPiece').value;renderStudio()};
$('fitExport').onclick=()=>{
    const lines=['BM Clothing Lab | target build '+reviewBuild,'Sex\tItem\tVariant\tObservation\tPreset\tName'];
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
$('stylePick').onchange=()=>{if(!rules.retail?.ink)$('shadePick').value='';$('shadePick').onchange()};
function resetPicks(){
    $('shadePick').value='';
    $('stylePick').value='';
}

let page=0, lastSearch;
const pageSize=60;
// Only labelled colourways of an exact style can share a card.
// The native pack/variant is separate. Each arrow selects a real catalogue ID.
function textureKey(item){
    const [name,colour]=item.label.split(' · ');
    if(!name||!colour)return item.id;
    return JSON.stringify([item.slot==='Tank'?'Tank tops':item.group,item.slot,item.sex,name,item.styleType]);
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
    BM.wearStyle(item);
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
    $('textureName').textContent=BM.caption(item,item.label);
    $('textureName').title=item.label+(options.debug?' / '+item.id:'');
    $('textureChip').style.backgroundColor=item.swatch||'transparent';
    for(const [id,step] of [['texturePrev',-1],['textureNext',1]]){
        const b=$(id),choice=textures[pos+step];
        b.disabled=!choice||!!comparison||previewed!==targetPreset;
        b.title=choice?.label||'';
        b.onclick=()=>{
            if(busy||b.disabled||!choice||!selected(item))return;
            fitFocus=choice.id;
            // A search filter may match only the old colour.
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
const menuIds=[...pedIds,'stylePick','shadePick','fitPiece'];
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
    for(const id of menuIds){
        const select=$(id),button=$(id+'Button');
        button.disabled=select.disabled||!select.options.length;
        button.textContent=select.selectedOptions[0]?.textContent||'';
        button.title=select.getAttribute('aria-label')+' · '+button.textContent;
        button.setAttribute('aria-label',button.title);
    }
}
function openPedFilter(button,select){
    const toggle=pedTrigger===button;
    closePedMenu();
    if(toggle||busy)return;
    (select.closest('dialog')||document.body).append(pedPopup);
    pedTrigger=button;
    button.setAttribute('aria-expanded','true');
    pedPopup.setAttribute('aria-label',select.getAttribute('aria-label'));
    pedPopup.replaceChildren(...Array.from(select.options).filter(option=>!option.disabled&&!option.hidden).map(option=>{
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
            syncPedFilters();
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
for(const id of menuIds){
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
    const kinds=[...new Set(presets.filter(selectableModel).map(i=>i.kind||'Presets'))].sort();
    $('pedKind').replaceChildren(new Option('All roles',''),...kinds.map(k=>new Option(k,k)));
    resetPedFilters();
}
function matchesPed(item){
    const [cell,age]=portraits[item.portrait||item.id]||[];
    const band=$('pedAge').value,kind=$('pedKind').value,photo=$('pedArt').value;
    return (!band||band===(age||'unknown'))&&(!kind||kind===(item.kind||'Presets'))&&
        (!photo||(photo==='yes')===(cell!=null));
}
// Sheet coordinates use 8 x 8 cells. A missing image keeps the category icon.
const sheetLoads=new Map();
function cardImage(art,item,models){
    if(models&&!document.documentElement.hasAttribute('data-media'))return;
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
    $('wearStyleLine').hidden=true;$('textureLine').hidden=true;
    const oldTop=$('categoryRail').scrollTop;
    const vertical=!$('categoryRail').hidden;
    const entries=[];
    for(const k of groups){
        const label=category==='Appearance'?(k==='Men'?'Male':'Female'):k==='Briefs'?'Underwear':k==='Tops'?'Tops / Tees':k;
        const b=control(label,group===k,()=>{
            $('wearSolo').hidden=true;group=k;resetPicks();$('filter').value='';$('presetGrid').scrollTop=0;
            renderStudio();if(!models)setFrame(cameraFor(k));
        });
        const members=choices.filter(i=>i.group===k);
        if(vertical){
            b.replaceChildren(symbol(categoryIcon(k)),span('categoryLabel',label));
            if(category==='Clothing'){
                const {tag,description}=clothingInfo(k);
                b.dataset.layer=tag;
                b.setAttribute('aria-label',label+' · '+description);
            }
            b.title=(category==='Clothing'?clothingInfo(k).description:k)+' · '+(textures?new Set(members.map(textureKey)).size:members.length)+' choices';
        }else b.append(span('total',members.length));
        b.dataset.category=k;
        entries.push(b);
    }
    if(rules.retail?.ink)entries.splice(0,entries.length,...BM.areaButtons(choices));
    const tabs=$('groups');
    if(vertical&&category==='Clothing')linkLayers(entries);
    const focused=tabs.contains(document.activeElement);
    tabs.replaceChildren(...entries);
    if(vertical)$('categoryRail').scrollTop=oldTop;
    if(focused)tabs.querySelector('[aria-pressed=true]')?.focus({preventScroll:true});
    const query=$('filter').value.trim().toLowerCase();
    $('filter').placeholder=models?(options.debug?'Search NPC, job or model ID':'Search NPC or job'):'Search by name or colour';
    fitTools(rules.retail?.ink?choices.filter(BM.inArea):choices,models,query);
    const style=models||$('stylePick').disabled?'':$('stylePick').value;
    const shade=models?'':$('shadePick').value;
    const terms=query.split(/\s+/).map(t=>t.replace(/^0x(?=[a-f0-9]{8}$)/,''));
    const available=choices.filter(i=>{
        if(!BM.inArea(i))return false;
        if(category==='Appearance'&&!matchesPed(i))return false;
        if((models||!query)&&i.group!==group)return false;
        if(!models&&shade&&shadeFor(i)!==shade)return false;
        if(!models&&style&&family(i)!==style)return false;
        if(!query)return true;
        const text=[i.label,category==='Clothing'?clothingInfo(i.group).tag+' '+clothingInfo(i.group).prefix:'',i.kind,i.code,i.model,i.group,i.id,models?portraits[i.portrait||i.id]?.[1]:''].join(' ').toLowerCase();
        return terms.every(term=>text.includes(term));
    });

    // Keep photo matches first in the remaining grid.
    if(models){
        const rank=i=>i.starterBody?-1:!i.code?0:portraits[i.id]?.[0]!=null?1:2;
        available.sort((a,b)=>rank(a)-rank(b));
    }
    const visible=textures?[...textureGroups(available).values()].map(items=>
        BM.representative(items)):available;
    if(textures)texturePicker(styles,available);
    const searchKey=JSON.stringify([category,group,query,style,shade]);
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
        const selected=item.parts?item.parts.every(p=>wear[p.slot]===p.id)&&!values(wear).some(id=>piece(id)?.layer==='Outer')
            :models?targetPreset===item.id:wear[item.slot]===item.id;
        const b=control('',selected,()=>item.parts?tryUniform(item):tryItem(item));
        b.dataset.item=item.id;
        if(item.model){
            b.classList.add('modelChoice');
            b.onclick=()=>tryItem(item);
        }else if(!models){
            b.classList.add('pieceChoice');
            b.onclick=()=>{
                if(busy&&!applyingPieces)return;
                fitFocus=item.id;
                tryItem(item);
            };
        }
        const [name,colour]=item.label.split(' · ');
        const art=span('art','');
        const key=Object.keys(colours).find(c=>(colour||name).toLowerCase().includes(c));
        if(item.swatch||key)art.style.color=item.swatch||colours[key];
        art.append(symbol(textures?categoryIcon(item.group):icons[item.slot]?item.slot:category));
        cardImage(art,item.portrait?{id:item.portrait}:item,models);
        if(!models||selected||options.debug)art.append(span('badge',selected?(previewed?(item.slot==='Hair colour'?'SELECTED':'ON NOW'):'TRYING'):String(start+index+1).padStart(2,'0')));
        const variants=textures&&styles.get(textureKey(item));
        if(rules.retail&&!rules.retail.room){
            const n=(variants||[item]).filter(v=>rules.retail.owned[v.id]).length;
            if(n)art.append(span('bmOwned',variants?.length>1?n+'/'+variants.length+' owned':'Owned'));
        }
        if(variants?.length>1)art.append(span('textureBadge',variants.length+' colours'));
        b.append(art,span('caption',name),span('variant',BM.caption(item,colour||item.kind||item.group)));
        b.title=models&&options.debug?[item.label,item.code,item.model].filter(Boolean).join(' / '):item.label;
        b.disabled=!item.model&&(!!comparison||!!(item.parts&&selected));
        if(item.model&&comparison)b.setAttribute('aria-disabled','true');
        return models?b:wardrobeCard(item,b);
    });
    $('presetGrid').replaceChildren(...cards);
    if(!cards.length)$('presetGrid').textContent='No matches for this model.';
    $('count').textContent=textures?visible.length+(visible.length===1?' style':' styles'):available.length+' choices';
    const shufflePool=available.filter(i=>!i.parts&&i.id!==targetPreset && wear[i.slot]!==i.id &&
            (models||(!reported.has(i.id)&&!['missing','clips'].includes(ratingOf(i.id)))));
    $('random').disabled=!shufflePool.length||!!comparison;
    $('random').onclick=()=>{
        if(!busy&&shufflePool.length){
            const choice=shufflePool[Math.floor(Math.random()*shufflePool.length)];
            if(!models)fitFocus=choice.id;
            tryItem(choice);
        }
    };
}
function offerSingleLayer(requested,next,conflict){
    if(!requested?.layer||!conflict||next[requested.slot]!==requested.id)return;
    const neighbours={Outer:['Mid','Dress','Base','Tank'],Mid:['Outer','Base','Tank'],Base:['Mid','Tank','Outer'],Tank:['Base','Mid','Outer'],Dress:['Outer']};
    const choices=values(next).map(piece);
    const other=neighbours[requested.layer]?.map(layer=>choices.find(i=>i?.layer===layer&&conflict[layer])).find(Boolean);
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
let outfitBase, outfitAttempted=false;
function enableCancel(){
    outfitAttempted=true;
    $('back').textContent='Cancel';
    $('back').title='Restore appearance from the start of this edit';
}
$('applyBody').onclick=()=>run(async()=>{
    const row=rows.get(editing);
    if(!bodyReady||!row||!previewed||previewed!==row.preset||comparison||locked())return;
    const draft=body.slice();
    outfitStatus('Saving body…','saving');
    try{
        const applied=await scene('body',{body:draft});
        if(!applied.ok)throw Error('Body preview unavailable on this model.');
        enableCancel();
        const result=await request('saveBody',{...outfitRequest(row),body:draft});
        if(!result.ok||!Number.isInteger(result.revision))throw Error(result.error||'Save unconfirmed');
        row.revision=result.revision;
        outfitStatus('Body saved');
    }catch(error){outfitStatus(error.message,'failed')}
});
let outfitMessageTimer;
function outfitStatus(text='',state='saved'){
    clearTimeout(outfitMessageTimer);
    $('outfitSave').textContent=text;
    $('outfitSave').dataset.state=state;
    if(text&&state==='saved')outfitMessageTimer=setTimeout(()=>outfitStatus(),3200);
}
function outfitRequest(row){
    return {menu:pedMenuId||undefined,slot:editing,citizen:row.citizen_id,
        preset:row.preset,revision:row.revision,base:outfitBase};
}
// changeLook runs inside the existing serial preview queue. Wait for the
// returned revision before submitting another edit, undo, cancel or Finish.
async function saveConfirmedOutfit(previous,requested){
    const row=rows.get(editing);
    if(!row||!rules.outfitAutosave||locked()||!catalogue.length)return;
    if(previewed!==row.preset){
        outfitStatus('Finish to save a new model','saving');
        return;
    }
    if(requested?.model||preserveWear){outfitStatus('Finish to save this look','saving');return;}
    if(previous.id===previewed&&JSON.stringify(previous.wear)===JSON.stringify(wear)
        &&JSON.stringify(previous.styles)===JSON.stringify(nativeStyles)
        &&JSON.stringify(previous.hair)===JSON.stringify(hairProfile))return;
    enableCancel();
    outfitStatus('Saving outfit…','saving');
    try{
        const result=await request('saveOutfit',{...outfitRequest(row),wear:{...wear},hair:hairProfile,styles:nativeStyles});
        if(!result.ok||!Number.isInteger(result.revision))throw Error(result.error||'No confirmation');
        row.revision=result.revision;
        outfitStatus(previous.wear['Hair colour']!==wear['Hair colour']&&wear['Hair colour']?'Colour selection saved':'Outfit saved');
    }catch(error){
        outfitStatus('Outfit save unconfirmed · '+error.message,'failed');
    }
}
async function changeLook(id,next,track=true,nextBody=body,requested=null,restore=null,compareOnly=false,selectionOrder=[]){
    if(locked()||(rules.retail&&id!==rows.get(editing)?.preset))return false;
    if(!BM.compatible(next))return false;
    if(!underwearRemovable&&id===targetPreset){
        next={...next};
        for(const key of underwearGroups)if(wear[key]&&!next[key])next[key]=wear[key];
    }
    const previous=snapshot(), valid=!!previewed, previousControls=bodyControls;
    body=nextBody.slice();
    const result=await previewPreset(id,{...next},false,restore,true,selectionOrder);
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
            const rejected=lastClothingError;
            const restored=await previewPreset(previous.id,previous.wear,false,previous);
            if(restored?.stopRetry)return false;
            if(previewed&&rejected)lastClothingError=rejected;
            if(previewed){
                $('previewStatus').textContent=why+' Previous look restored.';
                offerSingleLayer(requested,next,result?.layerConflict);
                return false;
            }
        }
        $('previewStatus').textContent=why+' Check Part IDs.';
        return false;
    }
    const fitWarning=BM.warning(wear);
    if(fitWarning)$('previewStatus').textContent=fitWarning;
    preserveWear=false;
    if(track&&!same(previous,snapshot())&&valid){
        past.push(previous);if(past.length>25)past.shift();future=[];
    }
    if(category==='Appearance')group=model(targetPreset).group;
    renderStudio();
    if(!compareOnly){await saveConfirmedOutfit(previous,requested);BM.draft();}
    return true;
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
    if(await changeLook(target.id,target.wear,false,target.body,null,target,true)){comparison=comparison?null:before;renderStudio();}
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
bindRange($('zoom').closest('label'),$('zoom'));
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
        const tile=$('slotGrid').querySelector('[aria-pressed=true]')?.getBoundingClientRect();
        const aim=tile?.width ? (tile.left+tile.right)/2 : (r.left+r.right)/2;
        if(r.width&&r.height)return {x:Math.max(r.left,Math.min(r.right,aim))/innerWidth,y:(r.top+r.bottom)/(2*innerHeight),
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
        if(busy||$('app').hidden)return;
        if(!$('editor').hidden||(!$('picker').hidden&&!$('app').classList.contains('roster-covering')))void scene('camera');
    });
}
const layoutObserver=new ResizeObserver(refreshLayout);
$('slotGrid').addEventListener('scroll',refreshLayout,{passive:true});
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
    if(onePieceGroups.includes(key)||key==='Briefs')return 'body';
    if (key==='Tattoos' || key==='Nails' || key==='Chest hair') return 'upper';
    if (['Hair & style','Details'].includes(category) || ['Glasses','Earrings','Hats','Masks','Helmets'].includes(key)) return 'face';
    if(['Shoes','Socks'].includes(key))return 'feet';
    if(['Trousers','Shorts','Skirts','Leggings'].includes(key))return 'legs';
    if(category==='Body')return key==='Legs'?'legs':key==='Build'?'body':'upper';
    if(category==='Appearance'||category==='Outfits')return 'body';
    return 'upper';
}

function selectSection(key) {
    if(!BM.tab(key)||options.categories[key]===false)return;
    if(rules.inventoryOnly&&['Clothing','Accessories','Outfits'].includes(key))return;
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
// One selection and one pending edit across the native leg slots.
function wearKey(item){
    const slot=rules?.retail?.inkSlots?.[item.id];
    if(item.group==='Tattoos'&&slot)return 'tattoo:'+slot;
    return ['bottom','Shorts','Skirts'].includes(item.slot)?'Bottoms':item.layer||item.slot;
}
const fullOutfitSlots=['E067789F','908852AF','1FA32872','AC82AD6B','596DBAB8'];
const separateSlots=['B7174333','3F50F104','1B3E549C','70D4BE6A','690FFEE0','1D4C528A','917311A8','A0E3AB7F'];
function replaces(a,b){
    if(a.slot===b.slot||wearKey(a)===wearKey(b))return true;
    const spans=(dress,other)=>dress.slot==='Dresses'&&(
        ['Tank','Base','Mid','Bottoms'].includes(wearKey(other))||
        (dress.group==='One-pieces'&&other.slot==='Vests'));
    return spans(a,b)||spans(b,a);
}
function nextWear(item,source=wear){
    const next={...source};
    const removing=next[item.slot]===item.id;
    if(item.slot==='Dresses'&&!removing){
        for(const code of separateSlots)next['off:'+code]='off';
        if(item.group==='One-pieces')for(const code of ['485EE834','AC641C9A'])next['off:'+code]='off';
    }
    const special=source.Dresses&&piece(source.Dresses);
    if(item.slot==='Dresses'||(!removing&&special&&replaces(item,special))){
        for(const code of fullOutfitSlots)next['off:'+code]='off';
    }
    if(removing)delete next[item.slot];
    else{
        for(const [slot,id] of Object.entries(next)){
            const worn=id!=='off'&&piece(id);
            if(worn&&replaces(worn,item))delete next[slot];
        }
        next[item.slot]=item.id;
    }
    return next;
}
function tryItem(item){
    if(item.model){
        if(comparison)return showCreatorHint('End comparison before switching models.');
        if(locked())return showCreatorHint('Character editing is disabled.');
        if(rules.retail)return showCreatorHint('Model changes are unavailable in a shop or wardrobe.');
        if(busy)return showCreatorHint('The previous action is still running. Try again when it finishes.');
        // Only an explicit model switch uses the starter measurements.
        const measurements=item.id===targetPreset?body:bodyOf({body:bodyReady?item.starterBody:null});
        return run(async()=>{
            const waiting=setTimeout(()=>showCreatorHint('Waiting for the game to preview '+item.label+'…'),3500);
            try{
                const ok=await changeLook(item.id,{...rules.defaults?.[item.id]},true,measurements,item);
                if(!ok)showCreatorHint(item.label+' · '+($('previewStatus').textContent||'Preview failed.'));
                else if(options.debug)showCreatorHint('Preview ready · '+item.label);
            }catch(error){
                showCreatorHint(item.label+' · '+error.message);
                throw error;
            }finally{clearTimeout(waiting)}
        });
    }
    if(comparison||locked())return;
    if(!underwearRemovable&&underwearGroups.includes(item.slot)&&wear[item.slot]===item.id)return;
    if(busy&&!applyingPieces)return;
    const key=wearKey(item);
    // A tank and tee share one selection even though only the tank fits under a shirt.
    for(const [pendingKey,choice] of pendingPieces){
        if(replaces(choice,item))pendingPieces.delete(pendingKey);
    }
    pendingPieces.set(key,item);
    if(applyingPieces){
        for(const b of $('presetGrid').querySelectorAll('.pieceChoice')){
            const row=piece(b.dataset.item);
            b.classList.toggle('queued',pendingPieces.get(wearKey(row))===row);
        }
        $('previewStatus').textContent='Next up · '+item.label;
        return;
    }
    run(async()=>{
        applyingPieces=true;
        $('editor').classList.add('applyingPieces');
        try{
            while(pendingPieces.size){
                if(fastLoad){
                    await new Promise(resolve=>setTimeout(resolve,60));
                    let next=wear,last;
                    const order=[];
                    for(const choice of pendingPieces.values()){
                        order.push(choice.id);
                        next=nextWear(choice,next);
                        last=choice;
                    }
                    pendingPieces.clear();
                    await BM.focus(last);
                    await changeLook(targetPreset,next,true,body,last,null,false,order);
                    continue;
                }
                const [key,choice]=pendingPieces.entries().next().value;
                pendingPieces.delete(key);
                await BM.focus(choice);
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
function textureStyles(previous,next,styles){
    const enabled=rules?.retail?.shirtStyles;
    const from=previous?.Shirts,to=next?.Shirts;
    if(!from||!to||from===to||!enabled?.[from]||!enabled[to])return styles;
    const a=piece(from),b=piece(to);
    if(!a||!b||textureKey(a)!==textureKey(b))return styles;
    // Each colour has a separate native item key. Keep the undo snapshot untouched.
    const source='s1B3E549C'+from, variant=styles?.[source];
    if(!['00000000','44E21C90','D0E9DCBF','F656C40F'].includes(variant))return styles;
    const mapped={...styles,['s1B3E549C'+to]:variant};
    delete mapped[source];
    return mapped;
}
async function previewPreset(id,next,reposition=false,restore=null,deferRender=false,selectionOrder=[]) {
    $('wearSolo').hidden=true;
    if(id!==targetPreset||reposition)lastClothingError='';
    const switchingModel = reposition || !previewed || previewed !== id;
    const styles=restore?restore.styles:switchingModel?undefined:textureStyles(wear,next,nativeStyles);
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
    // A model card starts from the ped's own hair, even if its ID matches
    // the saved character. Only explicit restores supply a hair snapshot.
    const hair=restore?.hair;
    const result = await scene('preview',{preset:id,wear,body,hair,styles,selectionOrder,restoreStyles:!!restore,frame,reposition,reset:!!restore?.reset,
        outfit:reposition?restore?.outfit:undefined,citizen_id:restore?.citizen_id,revision:restore?.revision});
    if(result.ok&&result.unsupported)unavailableCosmetics=result.unsupported;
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
    if(rows.has(slot)&&!pedMenuId&&!options.allowReEdit)throw Error('Editing saved characters is disabled.');
    editing = slot;past=[];future=[];comparison=null;originalDraft=null;angle=0;$('filter').value='';
    previewed = undefined;
    const row = rows.get(slot);
    outfitBase=row?.revision;
    outfitAttempted=false;
    outfitStatus();
    $('back').textContent=pedMenuId?'Cancel':'Back';
    $('back').title='';
    body=bodyOf(row);
    resetPedFilters();
    form.reset();$('zoom').value=$('zoom').defaultValue;
    $('zoom').refreshFill();
    const readOnly = Boolean(row?.preset && !rules.editing);
    $('identity').hidden = Boolean(row);
    $('identity').disabled = Boolean(row);
    $('description').value = row?.description || '';
    $('description').disabled = !options.showDescription||readOnly;
    $('editor').classList.toggle('readonly',readOnly);
    $('editorSlot').textContent = row ? row.first_name + ' ' + row.last_name : 'Slot ' + slot;
    $('editorTitle').textContent = row ? 'Appearance' : 'New character';
    targetPreset = row?.preset || presets.find(selectableModel)?.id;
    BM.reset();
    category=rules.retail?BM.initial():Object.keys(sections).filter(k=>k!=='Outfits').find(k=>options.categories[k]!==false && (k==='Appearance'||(k==='Body'?bodyReady:
        (!rules.inventoryOnly||!['Clothing','Accessories'].includes(k))&&catalogue.some(i=>allowed(i)&&sections[k].includes(i.group)))))||'Appearance';
    $('editor').classList.toggle('identityOnly',category==='Appearance'&&options.categories.Appearance===false);
    resetPicks();labVisible=false;fitFocus='';lastSearch=undefined;
    if(!targetPreset||!model(targetPreset))throw Error('No compatible character model is available.');
    group = category==='Appearance'?model(targetPreset).group:undefined;
    frame = 'body';
    const initial = {...(row?.preset ? row.wear : rules.defaults?.[targetPreset])};
    if(initial.Tattoos&&piece(initial.Tattoos)?.group==='Tattoos'){
        const id=initial.Tattoos;delete initial.Tattoos;initial[piece(id).slot]=id;
    }
    if(rules.inventoryOnly)$('reset').textContent='Reset cosmetics';
    for (const [slot,id] of Object.entries(initial)) {
        if (slot.startsWith('off:')&&id==='off') continue;
        if (!piece(id) || !allowed(piece(id))) delete initial[slot];
    }
    setPreviewCover(true, 'Preparing character…');
    show('editor');
    if (!row) form.elements.first_name.focus();
    markFrame();
    resetLook=null;
    const firstPreview=await previewPreset(targetPreset,{...initial},true,row?.preset?row:null);
    if(fastLoad&&previewed)resetLook=snapshot();
    preserveWear=false;
    if(!previewed && !firstPreview?.stopRetry && values(initial).length){
        await previewDefault(targetPreset,$('previewStatus').textContent);
        preserveWear=!!row?.preset;
        if(preserveWear) $('previewStatus').textContent='Showing the preset. Finish keeps your saved outfit. Choose Reset outfit to clear it.';
    }

    originalDraft=snapshot();renderStudio();BM.offerDraft();
}

// rage.tools Leonida image bounds in game metres, north up.
const mapBounds={west:-11264,north:10752,width:15360,height:19968};
function positionMap(){
    const view=$('mapViewport'),canvas=$('mapCanvas');
    if(!view.clientWidth||!view.clientHeight)return;
    const points=destinations.filter(s=>Number.isFinite(s.x)&&Number.isFinite(s.y)).map(s=>({x:s.x-mapBounds.west,y:mapBounds.north-s.y}));
    if(!points.length)return;
    const xs=points.map(p=>p.x),ys=points.map(p=>p.y);
    const w=view.clientWidth,h=view.clientHeight;
    const minX=Math.min(...xs),maxX=Math.max(...xs),minY=Math.min(...ys),maxY=Math.max(...ys);
    const scale=Math.min(w*.74/Math.max(maxX-minX,4500),h*.70/Math.max(maxY-minY,4500));
    const width=mapBounds.width*scale,height=mapBounds.height*scale;
    const origin=(size,total,centre)=>size/2-centre*scale;
    Object.assign(canvas.style,{width:width+'px',height:height+'px',
        left:origin(w,width,(minX+maxX)/2)+'px',top:origin(h,height,(minY+maxY)/2)+'px'});
    // Keep neighbouring destinations clickable even when the player saved at a named spawn.
    const placed=[];
    for(const pin of $('mapPins').children){
        const x=canvas.offsetLeft+width*parseFloat(pin.style.left)/100;
        const y=canvas.offsetTop+height*parseFloat(pin.style.top)/100;
        const size=pin.offsetWidth+4;
        let dx=0,dy=0;
        for(let i=0;i<121;i++){
            const radius=Math.ceil(i/12)*size,t=i*Math.PI/6;
            const a=radius*Math.cos(t),b=radius*Math.sin(t);
            if(x+a<size/2||x+a>w-size/2||y+b<size/2||y+b>h-size/2)continue;
            if(placed.some(p=>Math.hypot(x+a-p.x,y+b-p.y)<size-.01))continue;
            dx=a;dy=b;break;
        }
        placed.push({x:x+dx,y:y+dy});
        pin.style.marginLeft=dx+'px';pin.style.marginTop=dy+'px';
        pin.style.setProperty('--leader',Math.hypot(dx,dy)+'px');
        pin.style.setProperty('--direction',Math.atan2(-dy,-dx)+'rad');
    }
}
new ResizeObserver(positionMap).observe($('mapViewport'));
function selectSpawn(id){
    const selectedSpawn=destinations.find(s=>s.id===id)||destinations[0];
    if(!selectedSpawn){destination=undefined;$('mapName').textContent='No locations available';return}
    destination=selectedSpawn.id;
    for(const el of document.querySelectorAll('#spawn [data-destination]')){
        el.setAttribute('aria-pressed',String(el.dataset.destination===destination));
    }
    $('mapName').textContent=selectedSpawn.label;
}
async function openSpawn(){
    if(!options.spawnSelector){
        try{return await enterSelected()}
        catch(error){
            if(readyEntry){
                show('loading');
                $('retry').hidden=false;
            }else await picker();
            throw error;
        }
    }
    if(combined())return picker();
    show('spawn');
    drawSpawn(rows.get(selected));
}
function drawSpawn(row){
    destinations=spawns.slice();
    if(options.lastLocation&&row?.lastPosition){
        destinations.push({...row.lastPosition,id:'__last',label:'Last location',detail:'Resume'});
    }
    $('spawnCharacter').textContent=row?row.first_name+' '+row.last_name:'';
    $('enterCity').disabled=!destinations.length;
    $('spawnGrid').replaceChildren();
    $('mapPins').replaceChildren();
    for(const [index,spawn] of destinations.entries()){
        const number=spawn.id==='__last'?'↺':String(index+1).padStart(2,'0');
        const choose=()=>{
            if(readyEntry)return;
            selectSpawn(spawn.id);
            card.scrollIntoView({block:'nearest'});
        };
        const card=control('',false,choose),pin=control(number,false,choose);
        card.dataset.destination=pin.dataset.destination=spawn.id;
        card.className='arrivalCard';card.title=spawn.label;
        const text=span('arrivalInfo','');
        text.append(span('arrivalName',spawn.label),span('arrivalDetail',spawn.detail||''));
        card.append(span('arrivalNumber',number),text,span('arrivalTick','\u2713'));
        $('spawnGrid').append(card);
        if(!Number.isFinite(spawn.x)||!Number.isFinite(spawn.y))continue;
        const x=(spawn.x-mapBounds.west)/mapBounds.width,y=(mapBounds.north-spawn.y)/mapBounds.height;

        pin.style.left=x*100+'%';pin.style.top=y*100+'%';
        pin.setAttribute('aria-label',spawn.label);
        pin.title=spawn.label;
        $('mapPins').append(pin);
    }
    selectSpawn(destination);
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
    if(outfitAttempted && $('back').textContent!=='Exit without restoring'){
        const row=rows.get(editing);
        const result=await request('cancelOutfit',outfitRequest(row));
        if(!result.ok){
            outfitStatus('Restore unconfirmed. Last saved outfit may remain.','failed');
            $('back').textContent='Exit without restoring';
            $('back').title=result.error||'Could not restore outfit.';
            return;
        }
        row.revision=result.revision;
        outfitAttempted=false;
    }
    if(pedMenuId){
        const result=await scene('pedCancel');
        if(!result.ok)throw Error('Wait for the preview to finish.');
        hidePedMenu();
        return;
    }
    BM.clear();
    await scene('close');
    await picker();
}));
$('backToSlots').addEventListener('click', () => {
    if (!busy && !readyEntry) run(picker);
});
$('retry').addEventListener('click',()=>readyEntry?run(enterSelected):start());
$('editAppearance').addEventListener('click', () => run(() => openEditor(selected)));
$('continue').addEventListener('click', () => run(async () => {
    const row = rows.get(selected);
    if (!row) return;
    if (row.preset) {if(combined())await enterSelected();else await openSpawn()}
    else if(!options.allowReEdit)throw Error('This model is unavailable. Contact an administrator.');
    else await openEditor(selected);
}));
for (const [id, turn] of [['turnLeft', 'left'], ['turnRight', 'right']]) {
    $(id).addEventListener('click', () => run(() => {angle+=turn==='left'?-30:30;return scene('camera',{angle})}));
}
for(const [id,turn] of [['rosterLeft','left'],['rosterRight','right'],['rosterFront',null]]){
    $(id).onclick=()=>run(()=>scene('camera',turn?{turn}:{reset:true,roster:true}));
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
$('zoom').oninput = ()=>scene('camera',{zoom:Number($('zoom').value)});
$('homeCamera').onclick = () => {
    angle=0;$('zoom').value = $('zoom').defaultValue;
    frame = 'body';
    markFrame();
    $('zoom').refreshFill();
    void scene('camera',{reset:true});
};
$('reset').onclick = ()=>run(()=>resetLook?.id===targetPreset
    ? changeLook(targetPreset,resetLook.wear,true,body,null,{...resetLook,reset:true})
    : changeLook(targetPreset,{}));
let lookSession;
$('partsDialog').addEventListener('close',()=>{lookSession=null});
function showLookControls(s){
    $('lookIndex').textContent=(s.all?'All':s.index||'Off')+' / '+s.total;
    for(const key of ['lookPrev','lookNext','lookRetry','lookCurrent'])$(key).disabled=s.loading;
    $('lookRetry').disabled=s.loading||!s.index||s.all;
    $('lookScan').disabled=s.loading&&!s.scanning||!!s.stop;
    $('lookScan').textContent=s.stop?'Stopping...':s.scanning?'Stop':s.resume?'Resume scan':'Scan all';
    $('selectReport').disabled=s.loading;
}
async function fetchLook(s,n){
    if(s.cache.has(n))return;
    const r=await scene('inspectLook',{model:s.model,index:n});
    if(!r.ok||!r.report)throw Error(r.error||'Variation unavailable.');
    s.cache.set(n,r.report);
}
function combinedLooks(s,status){
    const seen=new Map(),reports=[],matches=[];
    for(let n=1;n<=s.total;n++){
        if(!s.cache.has(n))continue;
        const report=s.cache.get(n);
        reports.push(report);
        const rows=Array.from(report.matchAll(/^([a-f0-9]{8})[ \t]+([a-f0-9]{8})[ \t]+([a-f0-9]{8})\b/gim),
            m=>m.slice(1).join('/').toUpperCase()).sort().join(',');
        if(!rows)continue;
        if(seen.has(rows))matches.push(n+' = '+seen.get(rows));
        else seen.set(rows,n);
    }
    const summary=[status+' | '+reports.length+' / '+s.total+' variations'];
    if(matches.length)summary.push('Identical reported parts: '+matches.join(', '));
    return [summary.join('\n'),...reports].join('\n\n');
}
$('lookScan').onclick=async()=>{
    const s=lookSession;
    if(!s||!s.total)return;
    if(s.scanning){s.stop=true;showLookControls(s);return}
    if(s.loading)return;
    s.scanning=s.loading=true;
    s.all=true;s.index=0;
    showLookControls(s);
    let status='Scan complete',n=1;
    try{
        for(;n<=s.total;n++){
            if(s!==lookSession||!$('partsDialog').open)return;
            if(s.stop){status='Scan stopped';break}
            if(s.cache.has(n))continue;
            $('partReport').value='Reading variation '+n+' / '+s.total+'...';
            await fetchLook(s,n);
        }
    }catch(e){
        status='Variation '+n+' failed. '+e.message;
    }finally{
        s.scanning=s.loading=s.stop=false;
        s.resume=s.cache.size-1<s.total;
        if(s===lookSession&&$('partsDialog').open){
            $('partReport').value=combinedLooks(s,status);
            $('partReport').scrollTop=0;
            showLookControls(s);
        }
    }};
async function readLook(delta,refresh=false){
    const s=lookSession;
    if(!s||s.loading)return;
    s.all=false;
    if(delta)s.index=s.index?(s.index-1+delta+s.total)%s.total+1:delta>0?1:s.total;
    else if(!refresh)s.index=0;
    const n=s.index;
    if(refresh)s.cache.delete(n);
    s.loading=true;showLookControls(s);
    try{
        if(!s.cache.has(n)){
            $('partReport').value='Reading variation '+n+'...';
            await fetchLook(s,n);
            if(s!==lookSession)return;
        }
        $('partReport').value=s.cache.get(n);
    }catch(e){
        if(s===lookSession)$('partReport').value=e.message;
    }finally{
        s.loading=false;
        if(s===lookSession)showLookControls(s);
    }
}
$('lookPrev').onclick=()=>readLook(-1);
$('lookNext').onclick=()=>readLook(1);
$('lookCurrent').onclick=()=>readLook(0);
$('lookRetry').onclick=()=>readLook(0,true);
$('partIds').onclick=()=>run(async()=>{
    const data=await scene('parts');
    $('partReport').value=lastClothingError+(data.report||'Outfit data unavailable.');
    $('lookReader').hidden=true;
    $('selectReport').disabled=false;
    const s=lookSession={index:0,loading:false,cache:new Map([[0,$('partReport').value]])};
    $('partsDialog').showModal();
    const meta=await scene('inspectLook',{index:0});
    if(lookSession!==s||!meta.ok||!Number.isInteger(meta.total)||meta.total<1)return;
    s.model=meta.model;s.total=meta.total;
    showLookControls(s);
    $('lookReader').hidden=false;
});
$('selectReport').onclick=()=>{$('partReport').focus();$('partReport').select()};
$('closeParts').onclick=()=>$('partsDialog').close();
let removal;
$('removeSlot').onclick = ()=>confirmRemoval(rows.get(selected));
function confirmRemoval(row){
    if (busy || !row || (row.archived&&!rules.permanentDelete)) return;
    removal=row;
    $('removeTitle').textContent = (row.archived?'Delete archived character ':'Remove ')+row.first_name+' '+row.last_name+'?';
    $('archiveWarning').hidden=!!rules.permanentDelete;
    $('deleteWarning').hidden=!rules.permanentDelete;
    $('confirmRemove').textContent=rules.permanentDelete?'Delete permanently':'Remove character';
    $('archiveDialog').showModal();
    $('cancelRemove').focus();
};
$('cancelRemove').onclick = ()=>$('archiveDialog').close();
$('confirmRemove').onclick = ()=>run(async()=>{
    $('archiveDialog').close();
    const row=removal;
    removal=null;
    if(!row||rows.get(row.slot)!==row)throw new Error('Character changed. Reload the slots.');
    const result = await request(rules.permanentDelete?'deleteCharacter':'archive',{slot:row.slot,archived:!!row.archived,citizen:row.citizen_id,revision:row.revision,confirm:true});
    if (!result.ok) throw new Error(result.error || 'Could not remove that character.');
    if(rules.permanentDelete){
        try{localStorage.removeItem(['bm03',options.serverName,rules.draftScope,row.slot,row.citizen_id].join('.'))}catch{}
    }
    await loadSlots();
});
$('enterCity').addEventListener('click', () => run(enterSelected));
async function enterSelected(){return window.bmTravel ? window.bmTravel(enterConfirmed) : enterConfirmed()}
async function enterConfirmed(){
    if (!readyEntry) {
        status('Loading your spawn…');
        const prepared = await request('prepare', {slot: selected, destination});
        if (!prepared.ok) throw new Error(prepared.error || 'Could not prepare your spawn.');
        const staged = await scene('stage', prepared);
        if (!staged.ok) {
            if(combined())await picker();
            throw new Error(staged.error || 'Could not load that spawn.');
        }
        readyEntry = prepared.ticket;
        $('backToSlots').disabled = true;
        if(combined()){
            $('loading').querySelector('h1').textContent='Entering city…';
            show('loading');
            $('retry').hidden=true;
        }
    }
    const result = await request('enter', {slot: selected, ticket: readyEntry});
    if (!result.ok) {
        // A confirmed rejection allows another choice. A missing reply may have committed, so retry its ticket.
        if (result.retry !== true) {
            readyEntry = undefined;
            $('backToSlots').disabled = false;
            if(combined())await picker();
        }
        throw new Error(result.error || 'Could not select that character.');
    }
    $('app').hidden = true;
}
form.addEventListener('invalid',()=>selectSection('Appearance'),true);
form.addEventListener('submit', event => {
    event.preventDefault();
    run(async () => {
        if (comparison) throw new Error('Return to edit before finishing.');
        if (!previewed || previewed !== targetPreset) throw new Error('Load an appearance before saving.');
        const saved = rows.get(editing);
        const storedWear = catalogue.length && !preserveWear ? {...wear} : (saved?.preset === previewed ? saved.wear || {} : {});
        if (!outfitAttempted && !pedMenuId && saved?.preset && (!rules.editing || (saved.preset === previewed && JSON.stringify(saved.styles)===JSON.stringify(nativeStyles) && JSON.stringify(saved.hair)===JSON.stringify(hairProfile) && String(bodyOf(saved))===String(body) && saved.description === $('description').value.trim() && JSON.stringify(saved.wear) === JSON.stringify(storedWear)))) {
            BM.clear();
            await scene('close');
            selected = editing;
            await openSpawn();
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
        if(result.ok)BM.clear();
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
        configureInterface(ready.settings);
        await BM.init();
        underwearRemovable=ready.underwearRemovable!==false;
        catalogue=values(ready.wardrobe);
        savedPieces=ready.savedPieces || {};
        fastLoad=ready.fastLoad===true;
        wardrobeUnavailable=catalogue.length?'':(ready.wardrobeError || 'This client lacks individual clothing support.')+' Presets remain available and saved outfits are kept.';
        bodyMode=ready.bodyMode;
        bodyReady=ready.bodyReady===true;
        presets = values(ready.presets);
        reviewBuild='';
        if(catalogue.length&&ready.notesEnabled){
            try{
                const notes=await post('wardrobeNotes',{op:'read'});
                if(notes.ok){
                    reviews={...notes.reviews};reviewBuild=notes.build;
                }
            }catch(error){console.warn('Local wardrobe notes unavailable',error)}
        }
        spawns = values(ready.spawns);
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
        configureModels();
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
    $('zoom').value=$('zoom').defaultValue;
    show('loading');
    start();
}
window.addEventListener('message',event=>{
    if(event.data?.type==='bmRoomLive'&&!$('picker').hidden&&$('app').classList.contains('roster-covering')){
        $('app').classList.add('room-live');
    }
    if(event.data?.type==='bmWearProgress' && busy && !$('app').hidden){
        const {index,total,slot}=event.data;
        const line=(event.data.verb||'Applying')+' '+slot+' ('+index+' of '+total+')…';
        if(!$('editor').hidden){
            $('previewStatus').textContent=line;
            if(!$('wearing').hidden&&event.data.verb)$('layers').textContent=line;
        }
        else status(line);
    }
    if(event.data?.type==='bmPedMenu')openPedMenu(event.data);
    if(event.data?.type==='bmReturnToSlots' && $('app').hidden)returnToSlots();
});
const creatorLocale=initCreatorLanguage();
window.addEventListener('DOMContentLoaded',start,{once:true});
let hintTimer;
window.addEventListener('message', ({data}) => {
    if (data?.type === 'creatorHint')showCreatorHint(data.message);
});
function showCreatorHint(message){
    let hint = document.getElementById('creatorHint');
    if (!hint) {
        hint = document.createElement('div');
        hint.id = 'creatorHint';
        hint.setAttribute('role','status');
        document.body.appendChild(hint);
    }
    hint.textContent = message;
    clearTimeout(hintTimer);
    hintTimer = setTimeout(() => hint.remove(), 4500);
}
