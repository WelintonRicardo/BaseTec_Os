// BaseTec OS - site. JS mínimo, sem dependências.
(function(){
  var ENDPOINT = 'https://keskfeosicebeewcowwg.supabase.co/functions/v1/lista-espera';
  var EMAIL = 'atendimento@basetecos.com.br';

  var bg=document.getElementById('burger'), ln=document.getElementById('links');
  if(bg&&ln){bg.addEventListener('click',function(){var aberto=ln.classList.toggle('open');bg.setAttribute('aria-expanded',String(aberto));bg.setAttribute('aria-label',aberto?'Fechar menu':'Abrir menu')});
    ln.addEventListener('click',function(e){if(e.target.closest('a')){ln.classList.remove('open');bg.setAttribute('aria-expanded','false');bg.setAttribute('aria-label','Abrir menu')}});
    document.addEventListener('keydown',function(e){if(e.key==='Escape'&&ln.classList.contains('open')){ln.classList.remove('open');bg.setAttribute('aria-expanded','false');bg.setAttribute('aria-label','Abrir menu');bg.focus()}})}

  // Eventos locais para futura integração analítica. Nenhum provedor é carregado.
  document.addEventListener('click',function(e){var a=e.target.closest('[data-conversion]');if(a)document.dispatchEvent(new CustomEvent('basetec:conversion',{detail:{name:a.getAttribute('data-conversion')}}))});

  var els=[].slice.call(document.querySelectorAll('.rv'));
  if('IntersectionObserver' in window){
    var io=new IntersectionObserver(function(en){en.forEach(function(x){if(x.isIntersecting){x.target.classList.add('on');io.unobserve(x.target)}})},{threshold:.12});
    els.forEach(function(e){io.observe(e)});
  }else els.forEach(function(e){e.classList.add('on')});

  // contagem regressiva para a abertura
  var cd=document.getElementById('cd'), cdn=document.getElementById('cdn');
  if(cd&&cdn){
    var alvo=new Date(cd.getAttribute('data-alvo')).getTime();
    var tick=function(){
      var d=alvo-Date.now();
      if(d<=0){cd.querySelector('span').textContent='Pré-lançamento aberto!';cdn.textContent='Garanta sua vaga';return}
      var dias=Math.floor(d/864e5),h=Math.floor(d%864e5/36e5),m=Math.floor(d%36e5/6e4);
      cdn.innerHTML='<b>'+dias+'</b> dias <b>'+h+'</b> h <b>'+m+'</b> min';
    };
    tick();setInterval(tick,30000);
  }

  // lista de espera
  var fm=document.getElementById('fm');
  if(fm){fm.addEventListener('submit',function(e){
    e.preventDefault();
    var ok=document.getElementById('ok'),er=document.getElementById('er'),bt=document.getElementById('bt');
    ok.style.display='none';er.style.display='none';
    var d={};new FormData(fm).forEach(function(v,k){d[k]=String(v).trim().slice(0,200)});
    var dig=(d.whatsapp||'').replace(/\D/g,'');
    if(d.empresa.length<2||d.nome.length<2){er.textContent='Preencha o nome da empresa e o seu nome.';er.style.display='block';return}
    if(dig.length<10||dig.length>13){er.textContent='Confira o WhatsApp: use DDD e número.';er.style.display='block';return}
    bt.disabled=true;bt.textContent='Enviando...';
    fetch(ENDPOINT,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(d)})
      .then(function(r){return r.json().catch(function(){return {}}).then(function(j){if(!r.ok)throw new Error(j.erro||'erro');return j})})
      .then(function(){fm.reset();ok.style.display='block';ok.focus();document.dispatchEvent(new CustomEvent('basetec:conversion',{detail:{name:'waitlist_form_success'}}))})
      .catch(function(x){er.textContent=(x&&x.message&&x.message!=='erro'&&x.message!=='Failed to fetch')?x.message:'Não foi possível enviar agora. Tente de novo ou escreva para '+EMAIL+'.';er.style.display='block'})
      .then(function(){bt.disabled=false;bt.textContent='Garantir minha vaga'});
  })}
})();
