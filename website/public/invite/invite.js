'use strict';
const code=location.hash.slice(1);
if(/^[A-Z2-7]{26}$/.test(code)){
  const byId=id=>document.getElementById(id);
  const link=location.origin+'/invite/#'+code;
  byId('info').textContent='Откройте ссылку в приложении и проверьте профиль друга. После отправки заявки дождитесь подтверждения. Ссылка действует 24 часа и только один раз.';
  byId('actions').hidden=false;
  byId('open').href='intent://aniparser/account?invite='+code+'#Intent;scheme=app;package=ru.aniparser.aniparser_mobile;end';
  byId('copy').onclick=async()=>{
    try{await navigator.clipboard.writeText(link);byId('copy').textContent='Ссылка скопирована'}
    catch{const input=byId('manual');input.value=link;input.hidden=false;input.select()}
  };
}
