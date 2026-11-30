begin;
-- ローカルの一覧に依存せず、テスト終了時に元に戻す。
delete from private.filter_words;
select no_plan();
insert into auth.users(id) select ('08000000-0000-0000-0000-'||lpad(n::text,12,'0'))::uuid from generate_series(1,5) n;
insert into auth.sessions(id,user_id) select id,id from auth.users where id::text like '08000000%';
insert into private.members(id) select id from auth.users where id::text like '08000000%' and right(id::text,1) in ('1','2','3');
insert into private.consents select id,'18_plus',false,(select version from private.policy),now() from auth.users where id::text like '08000000%' and right(id::text,1)<>'5';
insert into private.profiles(id,name,name_normalized,avatar_path,avatar_version)
 select id,'招待試験'||right(id::text,1),'招待試験'||right(id::text,1),id||'/avatar.jpg',now() from private.members where id::text like '08000000%';
insert into private.street_icons(owner_id,street_id,path,published)
 select m.id,s.id,m.id||'/icon.jpg',true from private.members m cross join private.streets s where m.id::text like '08000000%' and not s.review;
create function pg_temp.login(n int default 1) returns void language sql as $$
 select set_config('request.jwt.claims',jsonb_build_object('sub','08000000-0000-0000-0000-'||lpad(n::text,12,'0'),'session_id','08000000-0000-0000-0000-'||lpad(n::text,12,'0'),'role','authenticated')::text,true);
$$;
create function pg_temp.api(op text,p jsonb default '{}') returns jsonb language sql as $$ select public.street_api(op,p)-'server_time'; $$;
update private.members set operator=true where right(id::text,1)='1' and id::text like '08000000%';
select pg_temp.login();
create temp table r(label text primary key,command_id uuid,body jsonb,result jsonb);
create function pg_temp.issue(label text, place jsonb default '{"lat":36,"lon":139.8333333}') returns jsonb language plpgsql as $$
declare cmd uuid; body jsonb; result jsonb; begin
 cmd:=(pg_temp.api('command_prepare','{"kind":"sticker_create"}')->>'id')::uuid;
 body:=jsonb_build_object('name',label,'place',place,'reason',' fixture ');
 result:=pg_temp.api('command_execute',jsonb_build_object('id',cmd,'body',body));
 insert into r values(label,cmd,body,result); return result;
end $$;
create function pg_temp.p(label text) returns jsonb language sql as $$ select jsonb_build_object('id',result->'id','reason','fixture') from r where r.label=$1; $$;
create function pg_temp.ids(labels text[]) returns jsonb language sql as $$ select jsonb_build_object('ids',jsonb_agg(result->'id' order by label)) from r where label=any(labels); $$;
create function pg_temp.install(label text) returns void language plpgsql as $$ begin
 perform pg_temp.api('op_sticker_step',pg_temp.p(label)||'{"step":"verified_locked"}');
 perform pg_temp.api('op_sticker_step',pg_temp.p(label)||'{"step":"installed"}');
end $$;
select is(pg_temp.api('street_get')->'area','null'::jsonb,'未公開の範囲は null');
select is(pg_temp.api('street_get')->'my_visit_count','0'::jsonb,'P-09 までは回数0');
select is(pg_temp.api('street_get')->'stickers','[]'::jsonb,'未公開のステッカーは見せない');
select is(pg_temp.api('op_stickers')->'stickers','[]'::jsonb,'空の運営一覧');
select is((select count(*) from private.operator_log),0::bigint,'§10-12 一覧は記録なし');
select pg_temp.issue('A');
select ok((select result->>'sticker_id' ~ ('^DX1-[0-9A-Z]{'||(private.constants()->>'sticker_id_length')||'}$') from r where label='A'),'ステッカー ID の形式');
select is((select reason from private.operator_log limit 1),'fixture','理由の前後の空白を除く');
select is((select count(*) from private.operator_log),1::bigint,'登録の記録1行');
select is(pg_temp.api('command_execute',(select jsonb_build_object('id',command_id,'body',body) from r where label='A')),(select result from r where label='A'),'受付再送は同じ結果');
select is((select count(*) from private.operator_log),1::bigint,'受付再送の副作用は1回だけ');
select is(pg_temp.api('command_status',(select jsonb_build_object('id',command_id) from r where label='A'))->'result',(select result from r where label='A'),'status の結果再構成');
select throws_ok(format('select pg_temp.api(''op_sticker_step'',%L)',pg_temp.p('A')||'{"step":"installed"}'),'PT422','invalid_input','§10-6 段飛ばしは拒否');
select pg_temp.install('A');
select is(pg_temp.api('op_sticker_step',pg_temp.p('A')||'{"step":"verified_locked"}')->>'state','installed','進んだ段の再送は戻さない');
select pg_temp.issue('B','{"lat":36,"lon":139.8345}');
select pg_temp.issue('C','{"lat":36.001,"lon":139.8333333}');
select pg_temp.issue('D','{"lat":36.0002,"lon":139.8335}');
select throws_ok(format('select pg_temp.api(''op_area_preview'',%L)',pg_temp.ids(array['A','B','C'])),'PT422','invalid_input','登録状態を選べない');
select pg_temp.install(label) from r where label<>'A';
create temp table before_log as select count(*) n from private.operator_log;
create temp table preview as select pg_temp.api('op_area_preview',pg_temp.ids(array['A','B','C','D'])) result;
select is(jsonb_array_length((select result->'area' from preview)),3,'内側の点は凸包の頂点に含めない');
select is((select count(*) from private.operator_log),(select n from before_log),'§10-12 仮表示に理由不要・記録なし');
select is(pg_temp.api('street_get')->'area','null'::jsonb,'仮表示は公開しない');
create temp table published as select pg_temp.api('op_area_publish',pg_temp.ids(array['A','B','C','D'])||'{"reason":"publish"}') result;
select is((select result->'area' from published),(select result->'area' from preview),'仮表示と公開の範囲が一致');
select is((select result->'area_version' from published),'1'::jsonb,'初めての公開の版');
select is(jsonb_array_length(pg_temp.api('street_get')->'stickers'),4,'内側も公開ステッカー');
select ok((select area_lat_lon->0<>area_lat_lon->(jsonb_array_length(area_lat_lon)-1) from private.streets where not review),'最初の点を最後に繰り返さない');
select ok((select sum((p->>'x')::float8*(q->>'y')::float8-(q->>'x')::float8*(p->>'y')::float8)>0 from private.streets,
 lateral jsonb_array_elements(area_xy) with ordinality e(p,n), lateral (select area_xy->(n::int%jsonb_array_length(area_xy)) q) f where not review),'平面で反時計回り');
select is((select jsonb_array_length(area_xy) from private.streets where not review),3,'平面座標も保存');
select is(pg_temp.api('op_sticker_step',pg_temp.p('A')||'{"step":"installed"}')->>'state','published','公開後の段の再送');
create temp table street_snapshot as select pg_temp.api('street_get') value;
select is(pg_temp.api('op_sticker_move',pg_temp.p('A')||'{"place":{"lat":36.002,"lon":139.832}}')->>'state','published','移設しても状態維持');
select is(pg_temp.api('street_get'),(select value from street_snapshot),'§10-10 移設後も公開時の範囲・場所');
select is(pg_temp.api('op_sticker_suspend',pg_temp.p('B'))->>'state','suspended','停止');
select is(pg_temp.api('street_get'),(select value from street_snapshot),'§10-10 停止後も範囲維持');
create temp table replacement as select pg_temp.api('op_sticker_replace',pg_temp.p('C')) value;
select is(pg_temp.api('op_sticker_replace',pg_temp.p('C')),(select value from replacement),'交換再送で新しい行を増やさない');
select is((select count(*) from private.stickers),5::bigint,'交換先は1件');
select is(pg_temp.api('street_get'),(select value from street_snapshot),'§10-10 交換後も範囲維持');
select ok((select n.state='registered' and n.name=o.name and n.place=o.place and n.sticker_id<>o.sticker_id from private.stickers o join private.stickers n on n.id=o.replacement_id),'交換は新 ID・登録状態・名前と場所をコピー');
select throws_ok(format('select pg_temp.api(''op_area_publish'',%L)',pg_temp.ids(array['A','B','C'])||'{"reason":"fixture"}'),'PT422','invalid_input','停止・交換済みを公開できない');
select is(pg_temp.api('street_get'),(select value from street_snapshot),'公開失敗で範囲と版を維持');
create temp table suspension as select pg_temp.api('op_sticker_suspend',pg_temp.p('B')) value;
select is(pg_temp.api('op_sticker_suspend',pg_temp.p('B')),(select value from suspension),'停止再送は時刻も同じ行');
select throws_ok(format('select pg_temp.api(''op_sticker_suspend'',%L)',pg_temp.p('C')),'PT422','invalid_input','交換済みは停止できない');
select throws_ok(format('select pg_temp.api(%L,%L)',op,pg_temp.p(label)||case when op='op_sticker_move' then '{"place":{"lat":36,"lon":139}}'::jsonb else '{"step":"installed"}' end),'PT422','invalid_input','停止・交換済みの '||op) from unnest(array['B','C']) label cross join unnest(array['op_sticker_move','op_sticker_step']) op;
select lives_ok(format('select pg_temp.api(''op_sticker_replace'',%L)',pg_temp.p('B')),'停止したものも交換できる');
select pg_temp.issue('E','{"lat":36.001,"lon":139.835}');
select pg_temp.install('E');
select is(pg_temp.api('op_area_publish',pg_temp.ids(array['A','D','E'])||'{"reason":"fixture"}')->'area_version','2'::jsonb,'再公開で版が1増える');
select isnt(pg_temp.api('street_get')->'area',(select value->'area' from street_snapshot),'再公開で移設を反映');
select pg_temp.issue('F','{"lat":36.002,"lon":139.836}');
select pg_temp.install('F');
select pg_temp.api('op_area_publish',pg_temp.ids(array['D','E','F'])||'{"reason":"fixture"}');
select is((select state from private.stickers where id=(pg_temp.p('A')->>'id')::uuid),'installed','選ばなかった公開中は設置済みへ');
select is(jsonb_array_length(pg_temp.api('street_get')->'stickers'),3,'再公開で選択を置き換える');
-- 状態別の移設許可。
select pg_temp.issue('Move');
select is(pg_temp.api('op_sticker_move',pg_temp.p('Move')||'{"place":{"lat":36,"lon":139}}')->>'state','registered','登録の移設');
select pg_temp.api('op_sticker_step',pg_temp.p('Move')||'{"step":"verified_locked"}');
select is(pg_temp.api('op_sticker_move',pg_temp.p('Move')||'{"place":{"lat":36,"lon":139}}')->>'state','verified_locked','照合済みの移設');
select is(pg_temp.api('op_sticker_move',pg_temp.p('A')||'{"place":{"lat":36,"lon":139}}')->>'state','installed','設置済みの移設');
-- 入力の境界と失敗時の記録なし。
create function pg_temp.bad_inputs() returns setof text language plpgsql as $$
declare op text; p jsonb; reason jsonb; before_count bigint; begin
 select count(*) into before_count from private.operator_log;
 foreach op in array array['op_sticker_step','op_sticker_move','op_sticker_replace','op_sticker_suspend','op_area_publish'] loop
  foreach reason in array array['null'::jsonb,'false','12','""','"   "',to_jsonb(repeat('a',(private.constants()->>'operator_reason_max')::int+1)),to_jsonb(E'a\nb'::text),to_jsonb(E'a\rb'::text),to_jsonb(chr(1)||'a')] loop
   p:=case when op='op_area_publish' then pg_temp.ids(array['D','E','F']) else pg_temp.p('A') end||jsonb_build_object('reason',reason);
   return next throws_ok(format('select pg_temp.api(%L,%L)',op,p),'PT422','invalid_input',op||' 理由の検査');
  end loop;
  return next throws_ok(format('select pg_temp.api(%L,%L)',op,pg_temp.p('A')-'reason'),'PT422','invalid_input',op||' 理由必須');
 end loop;
 return next is((select count(*) from private.operator_log),before_count,'失敗した操作は記録しない');
end $$;
select * from pg_temp.bad_inputs();
select lives_ok(format('select pg_temp.api(''op_sticker_move'',%L)',pg_temp.p('A')||jsonb_build_object('place','{"lat":36,"lon":139}'::jsonb,'reason',repeat('😀',(private.constants()->>'operator_reason_max')::int))),'理由はコードポイント・上限ちょうど');
select lives_ok(format('select pg_temp.api(''op_sticker_move'',%L)',pg_temp.p('A')||jsonb_build_object('place','{"lat":36,"lon":139}'::jsonb,'reason',E'a\tb')),'理由のタブ');
select throws_ok(format('select pg_temp.api(''op_sticker_move'',%L)',pg_temp.p('A')||jsonb_build_object('place',p)),'PT422','invalid_input','場所の検証') from unnest(array['null'::jsonb,'[]','{}','{"lat":"36","lon":139}','{"lat":91,"lon":139}','{"lat":36,"lon":181}','{"lat":36,"lon":139,"x":1}']) p;
select throws_ok(format('select pg_temp.api(''op_area_preview'',%L)',jsonb_build_object('ids',p)),'PT422','invalid_input','ids の検証') from unnest(array['null'::jsonb,'{}','[]','[1]','["bad"]',pg_temp.ids(array['D','E'])->'ids',jsonb_build_array(pg_temp.p('D')->'id',pg_temp.p('D')->'id',pg_temp.p('D')->'id')]) p;
create function pg_temp.create_bad(body jsonb) returns jsonb language plpgsql as $$ declare cmd jsonb; begin
 cmd:=pg_temp.api('command_prepare','{"kind":"sticker_create"}');
 return pg_temp.api('command_execute',jsonb_build_object('id',cmd->'id','body',body)); end $$;
select throws_ok(format('select pg_temp.create_bad(%L)',jsonb_build_object('name',n,'place','{"lat":36,"lon":139}'::jsonb,'reason','fixture')),'PT422','invalid_input','名前の検証') from unnest(array['',' ','日本語','a_b',E'a\tb',repeat('a',(private.constants()->>'sticker_name_max')::int+1)]) n;
select lives_ok(format('select pg_temp.create_bad(%L)',jsonb_build_object('name','  '||repeat('a',(private.constants()->>'sticker_name_max')::int)||'  ','place','{"lat":36,"lon":139}'::jsonb,'reason','fixture')),'名前の最大値・空白除去');
insert into private.filter_words(word) values('blockedfixture');
select throws_ok($q$select pg_temp.create_bad('{"name":"BlockedFixture","place":{"lat":36,"lon":139},"reason":"fixture"}')$q$,'PT422','content_blocked','ステッカー名の禁止語');
select throws_ok($q$select pg_temp.create_bad('{"name":"valid","place":{"lat":36,"lon":139}}')$q$,'PT422','invalid_input','登録も理由必須');
-- 平面の既知点と面積の閾値。
select ok(extensions.st_distance(extensions.st_transform(extensions.st_setsrid(extensions.st_makepoint(139.8333333,36),4326),private.street_projection()),extensions.st_makepoint(0,0))<0.000001,'投影の原点');
create function pg_temp.xy(x float8,y float8) returns jsonb language sql as $$ select jsonb_build_object('lat',extensions.st_y(p),'lon',extensions.st_x(p)) from (select extensions.st_transform(extensions.st_makepoint(x,y),private.street_projection(),4326) p) q; $$;
select pg_temp.issue('X',pg_temp.xy(0,0));
select pg_temp.issue('Y',pg_temp.xy(2,0));
select pg_temp.issue('Z',pg_temp.xy(1,0));
select pg_temp.install(label) from r where label in ('X','Y','Z');
select throws_ok(format('select pg_temp.api(''op_area_preview'',%L)',pg_temp.ids(array['X','Y','Z'])),'PT422','invalid_input','一直線');
select pg_temp.api('op_sticker_move',pg_temp.p('Z')||jsonb_build_object('place',pg_temp.xy(1,(private.constants()->>'area_min_square_meters')::float8-0.0001)));
select throws_ok(format('select pg_temp.api(''op_area_publish'',%L)',pg_temp.ids(array['X','Y','Z'])||'{"reason":"fixture"}'),'PT422','invalid_input','面積1㎡未満');
select pg_temp.api('op_sticker_move',pg_temp.p('Z')||jsonb_build_object('place',pg_temp.xy(1,(private.constants()->>'area_min_square_meters')::float8+0.0001)));
select lives_ok(format('select pg_temp.api(''op_area_preview'',%L)',pg_temp.ids(array['X','Y','Z'])),'面積1㎡以上');
select pg_temp.login(2);
select throws_ok(format('select pg_temp.api(%L,''{}'')',name),'PT403','operator_required','§10-1 一般会員 '||name) from private.operations() where audience='operator';
select throws_ok($q$select pg_temp.create_bad('{"name":"valid","place":{"lat":36,"lon":139},"reason":"fixture"}')$q$,'PT403','operator_required','一般会員の登録拒否');
select pg_temp.login();
-- 審査のデータを本番から見せない。
insert into private.stickers(sticker_id,street_id,name,place,state) select 'DX1-0000000000000000',id,'review','{"lat":36,"lon":139}','installed' from private.streets where review;
select ok(not exists(select 1 from jsonb_array_elements(pg_temp.api('op_stickers')->'stickers') s where s->>'name'='review'),'運営一覧から審査を外す');
select throws_ok(format('select pg_temp.api(''op_sticker_suspend'',%L)',(select jsonb_build_object('id',id,'reason','fixture') from private.stickers where name='review')),'PT404','not_found','審査の ID を直接送っても拒否');
update private.members set review=true where id='08000000-0000-0000-0000-000000000003';
insert into private.street_icons(owner_id,street_id,path,published) select '08000000-0000-0000-0000-000000000003',id,'fixture/review.jpg',true from private.streets where review;
select pg_temp.login(3);
select is(pg_temp.api('street_get')->>'id',(select id::text from private.streets where review),'審査会員には審査の街');
select is(pg_temp.api('street_get')->'stickers','[]'::jsonb,'審査会員には本番ステッカーなし');
select ok((select bool_and(relrowsecurity) from pg_class where oid in ('private.stickers'::regclass,'private.operator_log'::regclass)),'RLS 有効');
select ok(not exists(select 1 from pg_policies where schemaname='private' and tablename in ('stickers','operator_log')),'アプリ向け policy なし');
select ok(not has_table_privilege('authenticated','private.stickers','SELECT') and not has_table_privilege('authenticated','private.operator_log','INSERT'),'直接アクセス不可');
select pg_temp.login();
-- 全状態の操作と、成功した操作ごとの記録。状態の準備だけを fixture とする。
create function pg_temp.state_matrix() returns setof text language plpgsql as $$
declare st text; op text; ident uuid; before_count bigint; response jsonb; p jsonb; allowed boolean;
begin
 foreach st in array array['registered','verified_locked','installed','published','suspended','replaced'] loop
  foreach op in array array['op_sticker_move','op_sticker_suspend','verified_locked','installed'] loop
   ident:=private.sticker_new((select id from private.streets where not review),'matrix','{"lat":36,"lon":139}');
   update private.stickers set state=st where id=ident;
   p:=jsonb_build_object('id',ident,'reason','fixture');
   if op='op_sticker_move' then
    p:=p||'{"place":{"lat":36.001,"lon":139}}'; allowed:=st not in ('suspended','replaced');
   elsif op='op_sticker_suspend' then allowed:=st<>'replaced';
   else p:=p||jsonb_build_object('step',op); allowed:=st not in ('suspended','replaced') and not(st='registered' and op='installed');
   end if;
   select count(*) into before_count from private.operator_log;
   if allowed then
    response:=pg_temp.api(case when op in ('verified_locked','installed') then 'op_sticker_step' else op end,p);
    return next is((select count(*) from private.operator_log),before_count+1,st||' '||op||' 成功で記録1行');
    return next ok(exists(select 1 from private.operator_log where target_id=ident and operator_id=auth.uid() and reason='fixture' and created_at is not null),st||' 記録の対象・誰・理由・時刻');
   else
    return next throws_ok(format('select pg_temp.api(%L,%L)',case when op in ('verified_locked','installed') then 'op_sticker_step' else op end,p),'PT422','invalid_input',st||' '||op||' 拒否');
    return next is((select count(*) from private.operator_log),before_count,st||' 拒否は記録なし');
   end if;
  end loop;
 end loop;
end $$;
select * from pg_temp.state_matrix();
select throws_ok(format('select pg_temp.api(''op_sticker_step'',%L)',pg_temp.p('D')||jsonb_build_object('step',v)),'PT422','invalid_input','step の値・型') from unnest(array['null'::jsonb,'1','"published"','"registered"','"suspended"']) v;
select throws_ok($q$select pg_temp.api('op_sticker_suspend','{"id":"ffffffff-ffff-ffff-ffff-ffffffffffff","reason":"fixture"}')$q$,'PT404','not_found','存在しない ID');
select ok(extensions.st_distance(p,extensions.st_makepoint(0,1000))<0.2,'原点から真北1000m') from (select extensions.st_transform(extensions.st_project(extensions.st_setsrid(extensions.st_makepoint(139.8333333,36),4326)::extensions.geography,1000,0)::extensions.geometry,private.geographic_projection(),private.street_projection()) p) q;
select ok(extensions.st_distance(p,extensions.st_makepoint(1000,0))<0.2,'原点から真東1000m') from (select extensions.st_transform(extensions.st_project(extensions.st_setsrid(extensions.st_makepoint(139.8333333,36),4326)::extensions.geography,1000,pi()/2)::extensions.geometry,private.geographic_projection(),private.street_projection()) p) q;
select ok((select bool_and(not has_function_privilege('authenticated',p.oid,'EXECUTE') and not has_function_privilege('anon',p.oid,'EXECUTE')) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='private' and (p.proname like 'sticker_%' or p.proname like 'operator_%' or p.proname in ('street_dispatch','street_area','street_projection','geographic_projection'))),'P-08 内部関数は直接呼べない');
select * from finish();
rollback;
