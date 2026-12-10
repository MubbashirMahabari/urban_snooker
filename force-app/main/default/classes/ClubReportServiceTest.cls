@IsTest
private class ClubReportServiceTest {

    private static Club_Table__c createTable() {
        Club_Table__c tableRecord = new Club_Table__c(
            Name = 'Report Test Table',
            Table_Type__c = 'Snooker',
            Billing_Type__c = 'Per Hour',
            Hourly_Rate__c = 300,
            Frame_Rate__c = 50,
            Table_Status__c = 'Available',
            Is_Active__c = true
        );
        insert tableRecord;
        return tableRecord;
    }

    private static Player__c createPlayer() {
        Player__c player = new Player__c(
            Name = 'Report Test Player',
            Registration_Date__c = Date.today(),
            Is_Active__c = true
        );
        insert player;
        return player;
    }

    private static Playing_Session__c createCompletedSession(
        Id tableId,
        Decimal amount
    ) {
        Playing_Session__c sessionRecord = new Playing_Session__c(
            Club_Table__c = tableId,
            Session_Type__c = 'Hourly',
            Start_Time__c = System.now().addHours(-2),
            End_Time__c = System.now().addHours(-1),
            Session_Status__c = 'Completed',
            Duration_Minutes__c = 60,
            Total_Frames__c = 5,
            Applied_Hourly_Rate__c = 300,
            Total_Amount__c = amount,
            Billed_At__c = System.now()
        );
        insert sessionRecord;
        return sessionRecord;
    }

    @TestSetup
    static void setupTestData() {
        Club_Table__c tableRecord = createTable();
        Player__c player = createPlayer();

        Playing_Session__c sessionRecord =
            createCompletedSession(tableRecord.Id, 300);

        insert new Session_Player__c(
            Playing_Session__c = sessionRecord.Id,
            Player__c = player.Id,
            Frames_Participated__c = 5,
            Notes__c = 'Test participation'
        );

        insert new Payment__c(
            Playing_Session__c = sessionRecord.Id,
            Amount_Received__c = 100,
            Payment_Method__c = 'UPI',
            Payment_Date__c = System.now(),
            Payer_Name__c = 'Report Test Player',
            Payment_Notes__c = 'First payment'
        );

        insert new Payment__c(
            Playing_Session__c = sessionRecord.Id,
            Amount_Received__c = 50,
            Payment_Method__c = 'Cash',
            Payment_Date__c = System.now(),
            Payer_Name__c = 'Report Test Player',
            Payment_Notes__c = 'Second payment'
        );
    }

    @IsTest
    static void testGetPlayerHistory() {
        Player__c player = [
            SELECT Id
            FROM Player__c
            WHERE Name = 'Report Test Player'
            LIMIT 1
        ];

        Test.startTest();
        List<Session_Player__c> history =
            ClubReportService.getPlayerHistory(player.Id);
        Test.stopTest();

        System.assertEquals(1, history.size());
        System.assertEquals(
            5,
            history[0].Frames_Participated__c
        );
        System.assertEquals(
            'Completed',
            history[0].Playing_Session__r.Session_Status__c
        );
    }

    @IsTest
    static void testGetTableHistory() {
        Club_Table__c tableRecord = [
            SELECT Id
            FROM Club_Table__c
            WHERE Name = 'Report Test Table'
            LIMIT 1
        ];

        Test.startTest();
        List<Playing_Session__c> history =
            ClubReportService.getTableHistory(tableRecord.Id);
        Test.stopTest();

        System.assertEquals(1, history.size());
        System.assertEquals(300, history[0].Total_Amount__c);
    }

    @IsTest
    static void testGetRevenueSummary() {
        Test.startTest();
        ClubReportService.RevenueSummary summary =
            ClubReportService.getRevenueSummary(
                Date.today(),
                Date.today()
            );
        Test.stopTest();

        System.assertEquals(300, summary.totalBilled);
        System.assertEquals(150, summary.totalCollected);
        System.assertEquals(150, summary.outstanding);
    }

    @IsTest
    static void testGetPaymentMethodSummary() {
        Test.startTest();
        List<ClubReportService.PaymentMethodSummary> results =
            ClubReportService.getPaymentMethodSummary(
                Date.today(),
                Date.today()
            );
        Test.stopTest();

        System.assertEquals(2, results.size());

        Map<String, Decimal> amountsByMethod =
            new Map<String, Decimal>();

        for (ClubReportService.PaymentMethodSummary item : results) {
            amountsByMethod.put(
                item.paymentMethod,
                item.totalCollected
            );
        }

        System.assertEquals(100, amountsByMethod.get('UPI'));
        System.assertEquals(50, amountsByMethod.get('Cash'));
    }

    @IsTest
    static void testRejectInvalidRevenueDateRange() {
        Boolean exceptionThrown = false;

        Test.startTest();
        try {
            ClubReportService.getRevenueSummary(
                Date.today(),
                Date.today().addDays(-1)
            );
        } catch (AuraHandledException ex) {
            exceptionThrown = true;
        }
        Test.stopTest();

        System.assert(
            exceptionThrown,
            'Invalid date range should be rejected.'
        );
    }

    @IsTest
    static void testRejectMissingPlayerId() {
        Boolean exceptionThrown = false;

        Test.startTest();
        try {
            ClubReportService.getPlayerHistory(null);
        } catch (AuraHandledException ex) {
            exceptionThrown = true;
        }
        Test.stopTest();

        System.assert(
            exceptionThrown,
            'Missing player ID should be rejected.'
        );
    }
}
