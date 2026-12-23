// Shares the existing BM document. No second NUI focus owner or server requests.
(()=>{
    const app=document.getElementById('app')
    const label=document.createElement('div')
    label.id='routeLabel'
    app.append(label)
    window.bmTravel=async action=>{
        label.textContent=document.getElementById('mapName').textContent||'Leonida'
        app.classList.add('transit')
        try{return await action()}finally{app.classList.remove('transit')}
    }
})()

;(()=>{
    const grid=document.getElementById('slotGrid'),tools=document.querySelector('.rosterTools')
    function align(){
        const active=grid.querySelector('[aria-pressed=true]')
        tools.hidden=!active||active.disabled||active.classList.contains('vacant')
        if(tools.hidden)return
        const card=active.getBoundingClientRect(),rail=grid.getBoundingClientRect()
        const x=card.right-tools.offsetWidth*.76
        tools.style.setProperty('--action-y',(card.top+(card.height-tools.offsetHeight)/2)+'px')
        tools.style.setProperty('--action-x',Math.max(rail.left,Math.min(x,rail.right-tools.offsetWidth))+'px')
    }
    new MutationObserver(align).observe(grid,{childList:true,subtree:true,attributeFilter:['aria-pressed']})
    const size=new ResizeObserver(align)
    size.observe(grid)
    size.observe(tools)
    grid.addEventListener('scroll',align)
    window.addEventListener('resize',align)
})()



;(()=>{
    const panel=document.createElement('aside')
    panel.id='characterPanel'
    panel.innerHTML='<header class="entryBrand"><div><h1 data-server translate="no"></h1><small translate="no">Script made by <strong>Big Migs</strong></small></div></header><footer id="entryFooter"></footer>'
    const footer=panel.querySelector('footer')
    footer.before(document.querySelector('#rosterPreview .identityCaption'))
    footer.append(document.getElementById('continue'))
    document.getElementById('picker').append(panel)
})()
