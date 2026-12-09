begin;
select plan(1);
select pass('空のデータベースのテストを実行できる');
select * from finish();
rollback;
