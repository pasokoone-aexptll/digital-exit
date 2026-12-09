-- 運営記録の対象が退会した人なら null にできるようにする。
alter table private.operator_log alter column target_id drop not null;
