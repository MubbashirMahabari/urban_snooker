@IsTest
private class TableServiceTest {

    /**
     * Reusable valid table record.
     */
    private static Club_Table__c createTestTableRecord() {
        return new Club_Table__c(
            Name = 'Test Snooker Table',
            Table_Type__c = 'Snooker',
            Billing_Type__c = 'Per Frame',
            Frame_Rate__c = 50,
            Hourly_Rate__c = 300,
            Table_Status__c = 'Available',
            Is_Active__c = true
        );
    }

    /**
     * Test table registration.
     */
    @IsTest
    static void testCreateTable() {

        Club_Table__c tableRecord = createTestTableRecord();

        Test.startTest();
        Id tableId = TableService.createTable(tableRecord);
        Test.stopTest();

        Club_Table__c savedTable = [
            SELECT Id, Name, Table_Type__c, Billing_Type__c,
                   Frame_Rate__c, Table_Status__c, Is_Active__c
            FROM Club_Table__c
            WHERE Id = :tableId
        ];

        System.assertEquals('Test Snooker Table', savedTable.Name);
        System.assertEquals('Snooker', savedTable.Table_Type__c);
        System.assertEquals('Per Frame', savedTable.Billing_Type__c);
        System.assertEquals(50, savedTable.Frame_Rate__c);
        System.assertEquals('Available', savedTable.Table_Status__c);
        System.assertEquals(true, savedTable.Is_Active__c);
    }

    /**
     * Test retrieving active tables.
     */
    @IsTest
    static void testGetActiveTables() {

        Club_Table__c tableRecord = createTestTableRecord();
        insert tableRecord;

        Test.startTest();
        List<Club_Table__c> results = TableService.getActiveTables();
        Test.stopTest();

        System.assertEquals(1, results.size());
        System.assertEquals(tableRecord.Id, results[0].Id);
    }

    /**
     * Test retrieving available tables.
     */
    @IsTest
    static void testGetAvailableTables() {

        Club_Table__c availableTable = createTestTableRecord();
        insert availableTable;

        Club_Table__c maintenanceTable = createTestTableRecord();
        maintenanceTable.Name = 'Maintenance Table';
        maintenanceTable.Table_Status__c = 'Maintenance';
        insert maintenanceTable;

        Test.startTest();
        List<Club_Table__c> results =
            TableService.getAvailableTables();
        Test.stopTest();

        System.assertEquals(1, results.size());
        System.assertEquals(availableTable.Id, results[0].Id);
    }

    /**
     * Test retrieving a table by ID.
     */
    @IsTest
    static void testGetTableById() {

        Club_Table__c tableRecord = createTestTableRecord();
        insert tableRecord;

        Test.startTest();
        Club_Table__c result =
            TableService.getTableById(tableRecord.Id);
        Test.stopTest();

        System.assertEquals(tableRecord.Id, result.Id);
        System.assertEquals('Test Snooker Table', result.Name);
    }

    /**
     * Test updating table pricing.
     */
    @IsTest
    static void testUpdateTablePricing() {

        Club_Table__c tableRecord = createTestTableRecord();
        insert tableRecord;

        Test.startTest();

        TableService.updateTablePricing(
            tableRecord.Id,
            'Per Hour',
            null,
            350
        );

        Test.stopTest();

        Club_Table__c updatedTable = [
            SELECT Billing_Type__c, Frame_Rate__c, Hourly_Rate__c
            FROM Club_Table__c
            WHERE Id = :tableRecord.Id
        ];

        System.assertEquals('Per Hour', updatedTable.Billing_Type__c);
        System.assertEquals(null, updatedTable.Frame_Rate__c);
        System.assertEquals(350, updatedTable.Hourly_Rate__c);
    }

    /**
     * Test maintenance status.
     */
    @IsTest
    static void testMaintenanceStatus() {

        Club_Table__c tableRecord = createTestTableRecord();
        insert tableRecord;

        Test.startTest();

        TableService.setMaintenanceStatus(tableRecord.Id, true);

        Club_Table__c maintenanceTable = [
            SELECT Table_Status__c
            FROM Club_Table__c
            WHERE Id = :tableRecord.Id
        ];

        System.assertEquals('Maintenance', maintenanceTable.Table_Status__c);

        TableService.setMaintenanceStatus(tableRecord.Id, false);

        Test.stopTest();

        Club_Table__c availableTable = [
            SELECT Table_Status__c
            FROM Club_Table__c
            WHERE Id = :tableRecord.Id
        ];

        System.assertEquals('Available', availableTable.Table_Status__c);
    }

    /**
     * Test table deactivation.
     */
    @IsTest
    static void testDeactivateTable() {

        Club_Table__c tableRecord = createTestTableRecord();
        insert tableRecord;

        Test.startTest();
        TableService.deactivateTable(tableRecord.Id);
        Test.stopTest();

        Club_Table__c result = [
            SELECT Is_Active__c
            FROM Club_Table__c
            WHERE Id = :tableRecord.Id
        ];

        System.assertEquals(false, result.Is_Active__c);
    }

    /**
     * Test invalid frame billing configuration.
     */
    @IsTest
    static void testInvalidFrameRate() {

        Club_Table__c tableRecord = createTestTableRecord();
        tableRecord.Frame_Rate__c = 0;

        Test.startTest();

        try {
            TableService.createTable(tableRecord);
            System.assert(false, 'Expected TableException.');
        } catch (TableService.TableException ex) {
            System.assert(
                ex.getMessage().contains('frame rate')
            );
        }

        Test.stopTest();
    }

    /**
     * Test invalid hourly billing configuration.
     */
    @IsTest
    static void testInvalidHourlyRate() {

        Club_Table__c tableRecord = createTestTableRecord();
        tableRecord.Billing_Type__c = 'Per Hour';
        tableRecord.Hourly_Rate__c = 0;

        Test.startTest();

        try {
            TableService.createTable(tableRecord);
            System.assert(false, 'Expected TableException.');
        } catch (TableService.TableException ex) {
            System.assert(
                ex.getMessage().contains('hourly rate')
            );
        }

        Test.stopTest();
    }
}