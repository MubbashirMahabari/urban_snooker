public with sharing class PlayerService {

    public class PlayerException extends Exception {}

    /**
     * Register a new player.
     */
    @AuraEnabled
    public static Id createPlayer(Player__c player) {

        if (player == null) {
            throw new PlayerException('Player details are required.');
        }

        if (String.isBlank(player.Name)) {
            throw new PlayerException('Player name is required.');
        }

        player.Name = player.Name.trim();

        if (player.Registration_Date__c == null) {
            player.Registration_Date__c = Date.today();
        }

        player.Is_Active__c = true;

        try {
            Database.insert(player, AccessLevel.USER_MODE);
            return player.Id;
        } catch (DmlException ex) {
            throw new PlayerException(
                'Unable to register player: ' + ex.getDmlMessage(0)
            );
        }
    }

    /**
     * Retrieve all active players.
     */
    @AuraEnabled(cacheable=true)
    public static List<Player__c> getActivePlayers() {

        return [
            SELECT Id, Name, Mobile_Number__c,
                   Registration_Date__c, Notes__c, Is_Active__c
            FROM Player__c
            WHERE Is_Active__c = true
            WITH USER_MODE
            ORDER BY Name ASC
            LIMIT 200
        ];
    }

    /**
     * Retrieve one player by Salesforce record ID.
     */
    @AuraEnabled(cacheable=true)
    public static Player__c getPlayerById(Id playerId) {

        if (playerId == null) {
            throw new PlayerException('Player ID is required.');
        }

        List<Player__c> players = [
            SELECT Id, Name, Mobile_Number__c,
                   Registration_Date__c, Notes__c, Is_Active__c
            FROM Player__c
            WHERE Id = :playerId
            WITH USER_MODE
            LIMIT 1
        ];

        if (players.isEmpty()) {
            throw new PlayerException('Player record was not found.');
        }

        return players[0];
    }

    /**
     * Update permitted player information.
     * Does not allow changing registration date or active status here.
     */
    @AuraEnabled
    public static void updatePlayer(Player__c player) {

        if (player == null || player.Id == null) {
            throw new PlayerException('Valid player details are required.');
        }

        if (String.isBlank(player.Name)) {
            throw new PlayerException('Player name is required.');
        }

        try {
            Player__c existing = [
                SELECT Id, Name, Mobile_Number__c, Notes__c
                FROM Player__c
                WHERE Id = :player.Id
                WITH USER_MODE
                LIMIT 1
            ];

            existing.Name = player.Name.trim();
            existing.Mobile_Number__c = player.Mobile_Number__c;
            existing.Notes__c = player.Notes__c;

            Database.update(existing, AccessLevel.USER_MODE);

        } catch (QueryException ex) {
            throw new PlayerException('Player record was not found or access was denied.');
        } catch (DmlException ex) {
            throw new PlayerException(
                'Unable to update player: ' + ex.getDmlMessage(0)
            );
        }
    }

    /**
     * Deactivate a player instead of deleting the record.
     */
    @AuraEnabled
    public static void deactivatePlayer(Id playerId) {

        if (playerId == null) {
            throw new PlayerException('Player ID is required.');
        }

        try {
            Player__c player = [
                SELECT Id, Is_Active__c
                FROM Player__c
                WHERE Id = :playerId
                WITH USER_MODE
                LIMIT 1
            ];

            player.Is_Active__c = false;

            Database.update(player, AccessLevel.USER_MODE);

        } catch (QueryException ex) {
            throw new PlayerException('Player record was not found or access was denied.');
        } catch (DmlException ex) {
            throw new PlayerException(
                'Unable to deactivate player: ' + ex.getDmlMessage(0)
            );
        }
    }
}