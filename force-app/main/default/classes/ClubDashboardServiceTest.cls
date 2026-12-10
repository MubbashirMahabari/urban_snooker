@IsTest
private class ClubDashboardServiceTest {

    private static Club_Table__c createTable(
        String tableName,
        String status
    ) {
        Club_Table__c tableRecord = new Club_Table__c(
            Name = tableName,
            Table_Type__c = 'Snooker',
            Billing_Type__c = 'Per Hour',
            Hourly_Rate__c = 300,
            Frame_Rate__c = 50,
            Table_Status__c = status,
            Is_Active__c = true
        );
        insert tableRecord;
        return tableRecord;
    }

    private static Playing_Session__c createSession(
        Id tableId,
        String status,
        Decimal amount
    ) {
        Playing_Session__c sessionRecord = new Playing_Session__c(
            Club_Table__c = tableId,
            Session_Type__c = 'Hourly',
            Start_Time__c = System.now().addHours(-2),
            End_Time__c = status == 'Completed'
                ? System.now()
                : null,
            Session_Status__c = status,
            Duration_Minutes__c = status == 'Completed' ? 60 : null,
            Total_Amount__c = amount,
            Applied_Hourly_Rate__c = 300,
            Billed_At__c = status == 'Completed'
                ? System.now()
                : null
        );
        insert sessionRecord;
        return sessionRecord;
    }

    @IsTest
    static void testDashboardCalculations() {

        Club_Table__c table1 = createTable(
            'Table 1', 'Available'
        );
        Club_Table__c table2 = createTable(
            'Table 2', 'Available'
        );
        Club_Table__c table3 = createTable(
            'Table 3', 'Occupied'
        );
        createTable('Table 4', 'Maintenance');

        Playing_Session__c completedSession1 = createSession(
            table1.Id, 'Completed', 300
        );

        createSession(
            table2.Id, 'Completed', 200
        );

        createSession(
            table3.Id, 'Active', 0
        );

        insert new Payment__c(
            Playing_Session__c = completedSession1.Id,
            Amount_Received__c = 100,
            Payment_Method__c = 'UPI',
            Payment_Date__c = System.now(),
            Payment_Notes__c = 'Test payment'
        );

        Test.startTest();
        ClubDashboardService.DashboardData result =
            ClubDashboardService.getDashboardData();
        Test.stopTest();

        System.assertEquals(1, result.activeSessions);
        System.assertEquals(4, result.totalTables);
        System.assertEquals(2, result.availableTables);
        System.assertEquals(1, result.occupiedTables);
        System.assertEquals(1, result.maintenanceTables);

        System.assertEquals(500, result.todayBilled);
        System.assertEquals(100, result.todayCollected);
        System.assertEquals(400, result.totalOutstanding);

        System.assertEquals(1, result.activeSessionList.size());
    }

    @IsTest
    static void testEmptyDashboard() {

        Test.startTest();
        ClubDashboardService.DashboardData result =
            ClubDashboardService.getDashboardData();
        Test.stopTest();

        System.assertEquals(0, result.activeSessions);
        System.assertEquals(0, result.totalTables);
        System.assertEquals(0, result.availableTables);
        System.assertEquals(0, result.occupiedTables);
        System.assertEquals(0, result.maintenanceTables);
        System.assertEquals(0, result.todayBilled);
        System.assertEquals(0, result.todayCollected);
        System.assertEquals(0, result.totalOutstanding);
        System.assertEquals(0, result.activeSessionList.size());
    }
}
