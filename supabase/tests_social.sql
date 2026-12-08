-- Local behavior test for the social migration (run against a scratch DB with auth/storage stubs).
grant all on all tables in schema public to authenticated, anon, service_role;
grant execute on all functions in schema public, auth, storage to authenticated, anon, service_role;
revoke update (is_hidden, like_count, comment_count) on public.log_entries from authenticated, anon;
revoke update (is_hidden, like_count, comment_count) on public.custom_lists from authenticated, anon;
revoke update on public.comments from authenticated, anon;
\set A '''11111111-1111-1111-1111-111111111111'''
\set B '''22222222-2222-2222-2222-222222222222'''
set role authenticated;
select set_config('request.jwt.claim.sub', :A, false);
insert into terms_acceptances(user_id,version) values (auth.uid(),1);
insert into log_entries(id,user_id,show_id,show_name,rating,liked,review,tags) values ('a0000000-0000-0000-0000-000000000001',auth.uid(),1,'Spring Letters',9,true,'Lovely',array['healing']);
insert into log_entries(user_id,show_id,show_name,season_number,episode_number,rating) values (auth.uid(),1,'Spring Letters',1,3,8);
do $$ begin begin insert into log_entries(user_id,show_id,show_name,episode_number) values (auth.uid(),1,'X',3); raise notice 'FAIL ep without season'; exception when others then raise notice 'ok scope check'; end; end $$;
do $$ begin begin insert into log_entries(user_id,show_id,show_name,rating) values (auth.uid(),1,'X',11); raise notice 'FAIL rating 11'; exception when others then raise notice 'ok rating range'; end; end $$;
do $$ begin begin insert into log_entries(user_id,show_id,show_name,tags) values (auth.uid(),1,'X',array['fuck']); raise notice 'FAIL tag profanity'; exception when others then raise notice 'ok tag profanity'; end; end $$;
insert into drama_ratings(user_id,show_id,show_name,rating,liked) values (auth.uid(),1,'Spring Letters',9,true);
insert into custom_lists(id,user_id,name,ranked,description) values ('b0000000-0000-0000-0000-000000000001',auth.uid(),'Best',true,'mine');
insert into custom_list_items(list_id,show_id,show_name,position,note) values ('b0000000-0000-0000-0000-000000000001',1,'Spring Letters',1,'top');
insert into custom_lists(id,user_id,name,is_public) values ('b0000000-0000-0000-0000-000000000002',auth.uid(),'Secret',false);
do $$ begin begin update log_entries set like_count = 99 where user_id = auth.uid(); raise notice 'FAIL like_count writable'; exception when others then raise notice 'ok counters protected'; end; end $$;
do $$ begin begin insert into activities(actor_id,kind) values (auth.uid(),'logged'); raise notice 'FAIL activity insert'; exception when others then raise notice 'ok activities trigger-only'; end; end $$;
select badges from profiles where id = auth.uid();
-- B
select set_config('request.jwt.claim.sub', :B, false);
select count(*) as b_sees_public_lists from custom_lists;   -- 1 (private hidden)
select count(*) as b_sees_items from custom_list_items;
do $$ begin begin insert into comments(target_type,target_id,author_id,body) values ('log','a0000000-0000-0000-0000-000000000001',auth.uid(),'hi'); raise notice 'FAIL comment without terms'; exception when others then raise notice 'ok comment needs terms'; end; end $$;
insert into terms_acceptances(user_id,version) values (auth.uid(),1);
insert into comments(target_type,target_id,author_id,body) values ('log','a0000000-0000-0000-0000-000000000001',auth.uid(),'So true');
do $$ begin begin insert into comments(target_type,target_id,author_id,body) values ('list','b0000000-0000-0000-0000-000000000002',auth.uid(),'peek'); raise notice 'FAIL comment on private list'; exception when others then raise notice 'ok private list protected'; end; end $$;
do $$ begin begin insert into comments(target_type,target_id,author_id,body) values ('log','a0000000-0000-0000-0000-000000000001',auth.uid(),'shit review'); raise notice 'FAIL comment profanity'; exception when others then raise notice 'ok comment profanity'; end; end $$;
insert into likes(user_id,target_type,target_id) values (auth.uid(),'log','a0000000-0000-0000-0000-000000000001'), (auth.uid(),'list','b0000000-0000-0000-0000-000000000001');
do $$ begin begin insert into likes(user_id,target_type,target_id) values (auth.uid(),'list','b0000000-0000-0000-0000-000000000002'); raise notice 'FAIL like private'; exception when others then raise notice 'ok like private blocked'; end; end $$;
insert into follows(follower_id,followee_id) values (auth.uid(), :A);
do $$ begin begin insert into follows(follower_id,followee_id) values (auth.uid(), auth.uid()); raise notice 'FAIL self follow'; exception when others then raise notice 'ok no self follow'; end; end $$;
insert into drama_ratings(user_id,show_id,show_name,rating) values (auth.uid(),1,'Spring Letters',6);
select rating_histogram(1) as histogram;
select kind, actor_id = :A as by_a from activities order by created_at;   -- B sees A's (followed) + own
select * from friends_trending();
select member_summary(:A) as a_summary;
-- A sees incoming
select set_config('request.jwt.claim.sub', :A, false);
select like_count, comment_count from log_entries where id = 'a0000000-0000-0000-0000-000000000001';
select like_count from custom_lists where id = 'b0000000-0000-0000-0000-000000000001';
select kind from activities where subject_user_id = auth.uid() order by kind;
-- owner can delete B's comment on own log
delete from comments where target_id = 'a0000000-0000-0000-0000-000000000001';
-- A blocks B: B can't follow or comment any more
insert into blocks(blocker_id, blocked_id) values (auth.uid(), :B);
reset role;
select count(*) as comments_left_0, (select comment_count from log_entries where id='a0000000-0000-0000-0000-000000000001') as cc_0 from comments;
set role authenticated; select set_config('request.jwt.claim.sub', :B, false);
delete from follows where follower_id = auth.uid();
do $$ begin begin insert into follows(follower_id,followee_id) values (auth.uid(), '11111111-1111-1111-1111-111111111111'); raise notice 'FAIL follow blocker'; exception when others then raise notice 'ok blocked cannot follow'; end; end $$;
do $$ begin begin insert into comments(target_type,target_id,author_id,body) values ('log','a0000000-0000-0000-0000-000000000001',auth.uid(),'again'); raise notice 'FAIL blocked comment'; exception when others then raise notice 'ok blocked cannot comment'; end; end $$;
-- reports auto-hide a log after 3
reset role;
insert into auth.users values ('33333333-3333-3333-3333-333333333333'),('44444444-4444-4444-4444-444444444444');
insert into reports(reporter_id,target_type,target_id,reason) select u::uuid,'log','a0000000-0000-0000-0000-000000000001','spam'
  from unnest(array['22222222-2222-2222-2222-222222222222','33333333-3333-3333-3333-333333333333','44444444-4444-4444-4444-444444444444']) u;
select is_hidden from log_entries where id='a0000000-0000-0000-0000-000000000001';
-- deleting the log cleans likes/activities
delete from log_entries where id='a0000000-0000-0000-0000-000000000001';
select (select count(*) from likes where target_type='log') as log_likes, (select count(*) from activities where target_id='a0000000-0000-0000-0000-000000000001') as acts;
