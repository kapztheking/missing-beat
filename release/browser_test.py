from pathlib import Path
from playwright.sync_api import sync_playwright
with sync_playwright() as p:
 b=p.chromium.launch(executable_path='/usr/bin/chromium',args=['--no-sandbox'])
 page=b.new_page(viewport={'width':390,'height':844},is_mobile=True,has_touch=True)
 errors=[];page.on('pageerror',lambda e:errors.append(str(e)))
 page.goto((Path(__file__).resolve().parents[1]/'web/index.html').as_uri())
 assert page.input_value('#difficulty')=='easy';print('PASS easy default')
 page.click('[data-mode=solo]'); page.click('#choices button:text-is("%s")'%page.evaluate('deck[index].answer'));assert '100' in page.inner_text('#stats');print('PASS solo scoring')
 page.click('#home');page.select_option('#difficulty','hard');page.click('[data-mode=duel]');page.fill('#answer',page.evaluate('deck[index].answer'));page.click('#form button');assert 'P2 turn' in page.inner_text('#stats');print('PASS duel turn switching')
 page.click('#home');page.click('[data-mode=hang]');page.click('#hint');assert 'Hint' in page.inner_text('#hint');page.click('#pass');assert '5 lives' in page.inner_text('#stats');print('PASS hangman hint and pass')
 assert not errors,errors;print('PASS no browser script errors');b.close()
