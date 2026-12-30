-- The staging wipe, the same as the super admin's button (B365-088). The rules
-- and the list of tables are in the database: core.wipe_test_data.
select core.wipe_test_data(null, 'WIPE STAGING');
