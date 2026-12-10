@IsTest
private class SessionServiceTest {

    private static Player__c createPlayer(String playerName) {
        Player__c player = new Player__c(
            Name = playerName,
            Is_Active__c = true,
            Registration_Date__c = Date.today()
        );
        insert player;
        return player;
    }

    private static Club_Table__c createHourlyTable() {
        Club_Table__c tableRecord = new Club_Table__c(
            Name = 'Hourly Test Table',
            Table_Type__c = 'Snooker',
            Billing_Type__c = 'Per Hour',
            Hourly_Rate__c = 300,
            Table_Status__c = 'Available',
            Is_Active__c = true
        );
        insert tableRecord;
        return tableRecord;
    }

    private static Club_Table__c createFrameTable() {
        Club_Table__c tableRecord = new Club_Table__c(
            Name = 'Frame Test Table',
            Table_Type__c = 'Snooker',
            Billing_Type__c = 'Per Frame',
            Frame_Rate__c = 50,
            Table_Status__c = 'Available',
            Is_Active__c = true
        );
        insert tableRecord;
        return tableRecord;
    }

    @IsTest
    static void testStartHourlySessionWithMultiplePlayers() {

        Club_Table__c tableRecord = createHourlyTable();
        Player__c player1 = createPlayer('Player One');
        Player__c player2 = createPlayer('Player Two');

        Test.startTest();

        Id sessionId = SessionService.startSession(
            tableRecord.Id,
            'Hourly',
            new List<Id>{ player1.Id, player2.Id },
            null,
            'External Payer',
            'Hourly test session'
        );

        Test.stopTest();

        Playing_Session__c savedSession = [
            SELECT Id, Session_Type__c, Session_Status__c,
                   Start_Time__c, Applied_Hourly_Rate__c,
                   Payer_Name__c
            FROM Playing_Session__c
            WHERE Id = :sessionId
        ];

        List<Session_Player__c> participants = [
            SELECT Id, Player__c
            FROM Session_Player__c
            WHERE Playing_Session__c = :sessionId
        ];

        Club_Table__c updatedTable = [
            SELECT Table_Status__c
            FROM Club_Table__c
            WHERE Id = :tableRecord.Id
        ];

        System.assertEquals('Hourly', savedSession.Session_Type__c);
        System.assertEquals('Active', savedSession.Session_Status__c);
        System.assertNotEquals(null, savedSession.Start_Time__c);
        System.assertEquals(300, savedSession.Applied_Hourly_Rate__c);
        System.assertEquals('External Payer', savedSession.Payer_Name__c);
        System.assertEquals(2, participants.size());
        System.assertEquals('Occupied', updatedTable.Table_Status__c);
    }

    @IsTest
    static void testStartFrameSessionWithRegisteredPayer() {

        Club_Table__c tableRecord = createFrameTable();
        Player__c player = createPlayer('Frame Player');

        Test.startTest();

        Id sessionId = SessionService.startSession(
            tableRecord.Id,
            'Frame',
            new List<Id>{ player.Id },
            player.Id,
            null,
            'Frame test session'
        );

        Test.stopTest();

        Playing_Session__c savedSession = [
            SELECT Session_Type__c, Applied_Frame_Rate__c,
                   Payer_Player__c, Session_Status__c
            FROM Playing_Session__c
            WHERE Id = :sessionId
        ];

        System.assertEquals('Frame', savedSession.Session_Type__c);
        System.assertEquals(50, savedSession.Applied_Frame_Rate__c);
        System.assertEquals(player.Id, savedSession.Payer_Player__c);
        System.assertEquals('Active', savedSession.Session_Status__c);
    }

    @IsTest
    static void testCompleteHourlySession() {

        Club_Table__c tableRecord = createHourlyTable();
        Player__c player = createPlayer('Hourly Player');

        Id sessionId = SessionService.startSession(
            tableRecord.Id,
            'Hourly',
            new List<Id>{ player.Id },
            null,
            'Hourly Payer',
            null
        );

        Playing_Session__c sessionRecord = [
            SELECT Id, Start_Time__c
            FROM Playing_Session__c
            WHERE Id = :sessionId
        ];

        // Simulate a session that started 90 minutes ago.
        sessionRecord.Start_Time__c = System.now().addMinutes(-90);
        update sessionRecord;

        Test.startTest();
        SessionService.completeSession(sessionId, null);
        Test.stopTest();

        Playing_Session__c completedSession = [
            SELECT Session_Status__c, Duration_Minutes__c,
                   Total_Amount__c, End_Time__c, Billed_At__c
            FROM Playing_Session__c
            WHERE Id = :sessionId
        ];

        Club_Table__c updatedTable = [
            SELECT Table_Status__c
            FROM Club_Table__c
            WHERE Id = :tableRecord.Id
        ];

        System.assertEquals('Completed', completedSession.Session_Status__c);
        System.assert(completedSession.Duration_Minutes__c >= 89);
        System.assert(completedSession.Total_Amount__c > 0);
        System.assertNotEquals(null, completedSession.End_Time__c);
        System.assertNotEquals(null, completedSession.Billed_At__c);
        System.assertEquals('Available', updatedTable.Table_Status__c);
    }


@IsTest
static void testCompleteFrameSession() {

    Club_Table__c tableRecord = createFrameTable();
    Player__c player = createPlayer('Frame Billing Player');

    Id sessionId = SessionService.startSession(
        tableRecord.Id,
        'Frame',
        new List<Id>{ player.Id },
        null,
        'Frame Payer',
        null
    );

    // Simulate a session that started 10 minutes ago.
    Playing_Session__c sessionRecord = [
        SELECT Id, Start_Time__c
        FROM Playing_Session__c
        WHERE Id = :sessionId
    ];

    sessionRecord.Start_Time__c = System.now().addMinutes(-10);
    update sessionRecord;

    Test.startTest();
    SessionService.completeSession(sessionId, 3);
    Test.stopTest();

    Playing_Session__c completedSession = [
        SELECT Session_Status__c, Total_Frames__c,
               Total_Amount__c, Duration_Minutes__c
        FROM Playing_Session__c
        WHERE Id = :sessionId
    ];

    System.assertEquals(
        'Completed',
        completedSession.Session_Status__c
    );

    System.assertEquals(3, completedSession.Total_Frames__c);
    System.assertEquals(150, completedSession.Total_Amount__c);
    System.assert(completedSession.Duration_Minutes__c >= 9);
}


    @IsTest
    static void testCancelSession() {

        Club_Table__c tableRecord = createHourlyTable();
        Player__c player = createPlayer('Cancellation Player');

        Id sessionId = SessionService.startSession(
            tableRecord.Id,
            'Hourly',
            new List<Id>{ player.Id },
            null,
            'Cancellation Payer',
            null
        );

        Test.startTest();
        SessionService.cancelSession(
            sessionId,
            'Customer requested cancellation'
        );
        Test.stopTest();

        Playing_Session__c cancelledSession = [
            SELECT Session_Status__c, Cancel_Reason__c,
                   Total_Amount__c, End_Time__c
            FROM Playing_Session__c
            WHERE Id = :sessionId
        ];

        Club_Table__c updatedTable = [
            SELECT Table_Status__c
            FROM Club_Table__c
            WHERE Id = :tableRecord.Id
        ];

        System.assertEquals('Cancelled', cancelledSession.Session_Status__c);
        System.assertEquals(
            'Customer requested cancellation',
            cancelledSession.Cancel_Reason__c
        );
        System.assertEquals(0, cancelledSession.Total_Amount__c);
        System.assertNotEquals(null, cancelledSession.End_Time__c);
        System.assertEquals('Available', updatedTable.Table_Status__c);
    }

    @IsTest
    static void testRejectDuplicatePlayers() {

        Club_Table__c tableRecord = createHourlyTable();
        Player__c player = createPlayer('Duplicate Player');

        Test.startTest();

        try {
            SessionService.startSession(
                tableRecord.Id,
                'Hourly',
                new List<Id>{ player.Id, player.Id },
                null,
                'External Payer',
                null
            );

            System.assert(false, 'Expected SessionException.');

        } catch (SessionService.SessionException ex) {
            System.assert(
                ex.getMessage().contains('Duplicate players')
            );
        }

        Test.stopTest();
    }

    @IsTest
    static void testRejectOccupiedTable() {

        Club_Table__c tableRecord = createHourlyTable();
        Player__c player1 = createPlayer('First Session Player');
        Player__c player2 = createPlayer('Second Session Player');

        SessionService.startSession(
            tableRecord.Id,
            'Hourly',
            new List<Id>{ player1.Id },
            null,
            'First Payer',
            null
        );

        Test.startTest();

        try {
            SessionService.startSession(
                tableRecord.Id,
                'Hourly',
                new List<Id>{ player2.Id },
                null,
                'Second Payer',
                null
            );

            System.assert(false, 'Expected SessionException.');

        } catch (SessionService.SessionException ex) {
            System.assert(
                ex.getMessage().contains('not available')
            );
        }

        Test.stopTest();
    }
}
