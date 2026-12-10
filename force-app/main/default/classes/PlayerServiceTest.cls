@IsTest
private class PlayerServiceTest {

    @IsTest
    static void testCreatePlayer() {

        Player__c player = new Player__c(
            Name = 'Test Player',
            Mobile_Number__c = '9876543210',
            Notes__c = 'Test registration'
        );

        Test.startTest();
        Id playerId = PlayerService.createPlayer(player);
        Test.stopTest();

        Player__c savedPlayer = [
            SELECT Id, Name, Registration_Date__c, Is_Active__c
            FROM Player__c
            WHERE Id = :playerId
        ];

        System.assertEquals('Test Player', savedPlayer.Name);
        System.assertEquals(Date.today(), savedPlayer.Registration_Date__c);
        System.assertEquals(true, savedPlayer.Is_Active__c);
    }

    @IsTest
    static void testGetActivePlayers() {

        Player__c player = new Player__c(
            Name = 'Active Player',
            Is_Active__c = true
        );
        insert player;

        Test.startTest();
        List<Player__c> results = PlayerService.getActivePlayers();
        Test.stopTest();

        System.assertEquals(1, results.size());
        System.assertEquals(player.Id, results[0].Id);
    }

    @IsTest
    static void testGetPlayerById() {

        Player__c player = new Player__c(Name = 'Player Details');
        insert player;

        Test.startTest();
        Player__c result = PlayerService.getPlayerById(player.Id);
        Test.stopTest();

        System.assertEquals('Player Details', result.Name);
    }

    @IsTest
    static void testUpdatePlayer() {

        Player__c player = new Player__c(Name = 'Old Name');
        insert player;

        Player__c updateData = new Player__c(
            Id = player.Id,
            Name = 'Updated Name',
            Mobile_Number__c = '9876543210',
            Notes__c = 'Updated notes'
        );

        Test.startTest();
        PlayerService.updatePlayer(updateData);
        Test.stopTest();

        Player__c updated = [
            SELECT Name, Mobile_Number__c, Notes__c
            FROM Player__c
            WHERE Id = :player.Id
        ];

        System.assertEquals('Updated Name', updated.Name);
        System.assertEquals('9876543210', updated.Mobile_Number__c);
        System.assertEquals('Updated notes', updated.Notes__c);
    }

    @IsTest
    static void testDeactivatePlayer() {

        Player__c player = new Player__c(
            Name = 'Player To Deactivate',
            Is_Active__c = true
        );
        insert player;

        Test.startTest();
        PlayerService.deactivatePlayer(player.Id);
        Test.stopTest();

        Player__c result = [
            SELECT Is_Active__c
            FROM Player__c
            WHERE Id = :player.Id
        ];

        System.assertEquals(false, result.Is_Active__c);
    }

    @IsTest
    static void testInvalidPlayerName() {

        Player__c player = new Player__c();

        try {
            PlayerService.createPlayer(player);
            System.assert(false, 'Expected PlayerException.');
        } catch (PlayerService.PlayerException ex) {
            System.assert(ex.getMessage().contains('Player name'));
        }
    }
}