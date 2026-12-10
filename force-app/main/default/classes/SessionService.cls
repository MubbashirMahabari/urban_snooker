public with sharing class SessionService {

    public class SessionException extends Exception {}

    /**
     * Start a new playing session.
     * One table can have only one active session.
     * One payer is assigned to the entire session.
     */
    @AuraEnabled
    public static Id startSession(
        Id tableId,
        String sessionType,
        List<Id> playerIds,
        Id payerPlayerId,
        String payerName,
        String notes
    ) {

        if (tableId == null) {
            throw new SessionException('Table is required.');
        }

        if (sessionType != 'Hourly' && sessionType != 'Frame') {
            throw new SessionException('Invalid session type.');
        }

        if (playerIds == null || playerIds.isEmpty()) {
            throw new SessionException('At least one player is required.');
        }

        Set<Id> uniquePlayerIds = new Set<Id>(playerIds);

        if (uniquePlayerIds.size() != playerIds.size()) {
            throw new SessionException('Duplicate players are not allowed.');
        }

        if ((payerPlayerId == null && String.isBlank(payerName)) ||
            (payerPlayerId != null && !String.isBlank(payerName))) {
            throw new SessionException(
                'Provide exactly one responsible payer: a registered player or an external payer name.'
            );
        }

        try {
            // Lock the table to prevent simultaneous session starts.
            List<Club_Table__c> tables = [
                SELECT Id, Name, Billing_Type__c, Frame_Rate__c,
                       Hourly_Rate__c, Table_Status__c, Is_Active__c
                FROM Club_Table__c
                WHERE Id = :tableId
                FOR UPDATE
            ];

            if (tables.isEmpty()) {
                throw new SessionException('Table was not found.');
            }

            Club_Table__c tableRecord = tables[0];

            if (!tableRecord.Is_Active__c) {
                throw new SessionException('This table is inactive.');
            }

            if (tableRecord.Table_Status__c != 'Available') {
                throw new SessionException(
                    'Table is not available. Current status: ' +
                    tableRecord.Table_Status__c
                );
            }

            // Ensure session type matches the table billing configuration.
            if (sessionType == 'Hourly' &&
                tableRecord.Billing_Type__c != 'Per Hour') {
                throw new SessionException(
                    'This table is configured for Per Frame billing.'
                );
            }

            if (sessionType == 'Frame' &&
                tableRecord.Billing_Type__c != 'Per Frame') {
                throw new SessionException(
                    'This table is configured for Per Hour billing.'
                );
            }

            if (sessionType == 'Hourly' &&
                (tableRecord.Hourly_Rate__c == null ||
                 tableRecord.Hourly_Rate__c <= 0)) {
                throw new SessionException('Valid hourly rate is required.');
            }

            if (sessionType == 'Frame' &&
                (tableRecord.Frame_Rate__c == null ||
                 tableRecord.Frame_Rate__c <= 0)) {
                throw new SessionException('Valid frame rate is required.');
            }

            // Validate all participating players.
            List<Player__c> players = [
                SELECT Id, Name, Is_Active__c
                FROM Player__c
                WHERE Id IN :uniquePlayerIds
            ];

            if (players.size() != uniquePlayerIds.size()) {
                throw new SessionException(
                    'One or more selected players were not found.'
                );
            }

            for (Player__c player : players) {
                if (!player.Is_Active__c) {
                    throw new SessionException(
                        'Inactive player cannot join a new session: ' +
                        player.Name
                    );
                }
            }

            // Resolve the responsible payer.
            String resolvedPayerName;

            if (payerPlayerId != null) {
                List<Player__c> payers = [
                    SELECT Id, Name, Is_Active__c
                    FROM Player__c
                    WHERE Id = :payerPlayerId
                    LIMIT 1
                ];

                if (payers.isEmpty() || !payers[0].Is_Active__c) {
                    throw new SessionException(
                        'Responsible payer was not found or is inactive.'
                    );
                }

                resolvedPayerName = payers[0].Name;

            } else {
                resolvedPayerName = payerName.trim();
            }

            // Create the session and preserve the original price.
            Playing_Session__c sessionRecord =
                new Playing_Session__c();

            sessionRecord.Club_Table__c = tableRecord.Id;
            sessionRecord.Session_Type__c = sessionType;
            sessionRecord.Start_Time__c = System.now();
            sessionRecord.Session_Status__c = 'Active';
            sessionRecord.Notes__c = notes;
            sessionRecord.Payer_Player__c = payerPlayerId;
            sessionRecord.Payer_Name__c = resolvedPayerName;

            if (sessionType == 'Hourly') {
                sessionRecord.Applied_Hourly_Rate__c =
                    tableRecord.Hourly_Rate__c;
            } else {
                sessionRecord.Applied_Frame_Rate__c =
                    tableRecord.Frame_Rate__c;
            }

            Database.insert(sessionRecord, AccessLevel.USER_MODE);

            // Create participant records.
            List<Session_Player__c> participants =
                new List<Session_Player__c>();

            for (Id playerId : uniquePlayerIds) {
                participants.add(
                    new Session_Player__c(
                        Playing_Session__c = sessionRecord.Id,
                        Player__c = playerId
                    )
                );
            }

            Database.insert(participants, AccessLevel.USER_MODE);

            // Mark the table occupied.
            tableRecord.Table_Status__c = 'Occupied';

            Database.update(tableRecord, AccessLevel.USER_MODE);

            return sessionRecord.Id;

        } catch (DmlException ex) {
            throw new SessionException(
                'Unable to start session: ' + ex.getDmlMessage(0)
            );
        }
    }

    /**
     * Complete a session and calculate its final bill.
     *
     * For Hourly sessions, billing uses actual elapsed minutes.
     * For Frame sessions, billing uses total frames played.
     * Duration is recorded for both session types.
     */
    @AuraEnabled
    public static void completeSession(
        Id sessionId,
        Integer totalFrames
    ) {

        if (sessionId == null) {
            throw new SessionException('Session ID is required.');
        }

        try {
            // Read the table reference, then lock in consistent order.
            List<Playing_Session__c> initialSessions = [
                SELECT Id, Club_Table__c
                FROM Playing_Session__c
                WHERE Id = :sessionId
                LIMIT 1
            ];

            if (initialSessions.isEmpty()) {
                throw new SessionException('Session was not found.');
            }

            Id tableId = initialSessions[0].Club_Table__c;

            List<Club_Table__c> tables = [
                SELECT Id, Table_Status__c
                FROM Club_Table__c
                WHERE Id = :tableId
                FOR UPDATE
            ];

            if (tables.isEmpty()) {
                throw new SessionException('Session table was not found.');
            }

            List<Playing_Session__c> sessions = [
                SELECT Id, Club_Table__c, Session_Type__c,
                       Start_Time__c, Applied_Hourly_Rate__c,
                       Applied_Frame_Rate__c, Session_Status__c,
                       Total_Frames__c, Duration_Minutes__c,
                       Total_Amount__c, End_Time__c, Billed_At__c
                FROM Playing_Session__c
                WHERE Id = :sessionId
                FOR UPDATE
            ];

            Playing_Session__c sessionRecord = sessions[0];
            Club_Table__c tableRecord = tables[0];

            if (sessionRecord.Session_Status__c != 'Active') {
                throw new SessionException(
                    'Only active sessions can be completed.'
                );
            }

            DateTime endTime = System.now();

            Decimal durationMinutes =
                Decimal.valueOf(
                    String.valueOf(
                        endTime.getTime() -
                        sessionRecord.Start_Time__c.getTime()
                    )
                ) / 60000;

            durationMinutes =
                durationMinutes.setScale(2, RoundingMode.HALF_UP);

            if (durationMinutes <= 0) {
                throw new SessionException(
                    'Session duration must be greater than zero.'
                );
            }

            Decimal totalAmount;

            if (sessionRecord.Session_Type__c == 'Hourly') {

                if (sessionRecord.Applied_Hourly_Rate__c == null ||
                    sessionRecord.Applied_Hourly_Rate__c <= 0) {
                    throw new SessionException(
                        'Session hourly rate is invalid.'
                    );
                }

                totalAmount =
                    (durationMinutes / 60) *
                    sessionRecord.Applied_Hourly_Rate__c;

            } else if (sessionRecord.Session_Type__c == 'Frame') {

                if (totalFrames == null || totalFrames <= 0) {
                    throw new SessionException(
                        'Enter at least one completed frame.'
                    );
                }

                if (sessionRecord.Applied_Frame_Rate__c == null ||
                    sessionRecord.Applied_Frame_Rate__c <= 0) {
                    throw new SessionException(
                        'Session frame rate is invalid.'
                    );
                }

                sessionRecord.Total_Frames__c = totalFrames;

                totalAmount =
                    totalFrames *
                    sessionRecord.Applied_Frame_Rate__c;

            } else {
                throw new SessionException('Invalid session type.');
            }

            sessionRecord.End_Time__c = endTime;
            sessionRecord.Duration_Minutes__c = durationMinutes;
            sessionRecord.Total_Amount__c =
                totalAmount.setScale(2, RoundingMode.HALF_UP);
            sessionRecord.Session_Status__c = 'Completed';
            sessionRecord.Billed_At__c = endTime;

            tableRecord.Table_Status__c = 'Available';

            Database.update(
                new List<SObject>{ sessionRecord, tableRecord },
                AccessLevel.USER_MODE
            );

        } catch (DmlException ex) {
            throw new SessionException(
                'Unable to complete session: ' + ex.getDmlMessage(0)
            );
        }
    }

    /**
     * Cancel an active session without generating a bill.
     */
    @AuraEnabled
    public static void cancelSession(
        Id sessionId,
        String cancellationReason
    ) {

        if (sessionId == null) {
            throw new SessionException('Session ID is required.');
        }

        if (String.isBlank(cancellationReason)) {
            throw new SessionException(
                'Cancellation reason is required.'
            );
        }

        try {
            List<Playing_Session__c> initialSessions = [
                SELECT Id, Club_Table__c
                FROM Playing_Session__c
                WHERE Id = :sessionId
                LIMIT 1
            ];

            if (initialSessions.isEmpty()) {
                throw new SessionException('Session was not found.');
            }

            Id tableId = initialSessions[0].Club_Table__c;

            List<Club_Table__c> tables = [
                SELECT Id, Table_Status__c
                FROM Club_Table__c
                WHERE Id = :tableId
                FOR UPDATE
            ];

            if (tables.isEmpty()) {
                throw new SessionException('Session table was not found.');
            }

            List<Playing_Session__c> sessions = [
                SELECT Id, Session_Status__c, End_Time__c,
                       Cancel_Reason__c, Total_Amount__c
                FROM Playing_Session__c
                WHERE Id = :sessionId
                FOR UPDATE
            ];

            Playing_Session__c sessionRecord = sessions[0];
            Club_Table__c tableRecord = tables[0];

            if (sessionRecord.Session_Status__c != 'Active') {
                throw new SessionException(
                    'Only active sessions can be cancelled.'
                );
            }

            sessionRecord.Session_Status__c = 'Cancelled';
            sessionRecord.End_Time__c = System.now();
            sessionRecord.Cancel_Reason__c =
                cancellationReason.trim();
            sessionRecord.Total_Amount__c = 0;

            tableRecord.Table_Status__c = 'Available';

            Database.update(
                new List<SObject>{ sessionRecord, tableRecord },
                AccessLevel.USER_MODE
            );

        } catch (DmlException ex) {
            throw new SessionException(
                'Unable to cancel session: ' + ex.getDmlMessage(0)
            );
        }
    }
}
