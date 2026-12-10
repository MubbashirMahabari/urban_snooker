public with sharing class TableService {

    public class TableException extends Exception {}

    /**
     * Validate table configuration.
     */
    private static void validateTable(Club_Table__c tableRecord) {

        if (tableRecord == null) {
            throw new TableException('Table details are required.');
        }

        if (String.isBlank(tableRecord.Name)) {
            throw new TableException('Table name is required.');
        }

        if (String.isBlank(tableRecord.Table_Type__c)) {
            throw new TableException('Table type is required.');
        }

        if (String.isBlank(tableRecord.Billing_Type__c)) {
            throw new TableException('Billing type is required.');
        }

        if (tableRecord.Frame_Rate__c != null &&
            tableRecord.Frame_Rate__c < 0) {
            throw new TableException('Frame rate cannot be negative.');
        }

        if (tableRecord.Hourly_Rate__c != null &&
            tableRecord.Hourly_Rate__c < 0) {
            throw new TableException('Hourly rate cannot be negative.');
        }

        if (tableRecord.Billing_Type__c == 'Per Frame' &&
            (tableRecord.Frame_Rate__c == null ||
             tableRecord.Frame_Rate__c <= 0)) {
            throw new TableException(
                'A positive frame rate is required for Per Frame billing.'
            );
        }

        if (tableRecord.Billing_Type__c == 'Per Hour' &&
            (tableRecord.Hourly_Rate__c == null ||
             tableRecord.Hourly_Rate__c <= 0)) {
            throw new TableException(
                'A positive hourly rate is required for Per Hour billing.'
            );
        }
    }

    /**
     * Register a new table.
     */
    @AuraEnabled
    public static Id createTable(Club_Table__c tableRecord) {

        validateTable(tableRecord);

        tableRecord.Table_Status__c = 'Available';
        tableRecord.Is_Active__c = true;

        try {
            Database.insert(tableRecord, AccessLevel.USER_MODE);
            return tableRecord.Id;

        } catch (DmlException ex) {
            throw new TableException(
                'Unable to create table: ' + ex.getDmlMessage(0)
            );
        }
    }

    /**
     * Retrieve active tables.
     */
    @AuraEnabled(cacheable=true)
    public static List<Club_Table__c> getActiveTables() {

        return [
            SELECT Id, Name, Table_Type__c, Billing_Type__c,
                   Frame_Rate__c, Hourly_Rate__c,
                   Table_Status__c, Is_Active__c
            FROM Club_Table__c
            WHERE Is_Active__c = true
            WITH USER_MODE
            ORDER BY Name ASC
            LIMIT 200
        ];
    }

    /**
     * Retrieve available tables.
     */
    @AuraEnabled(cacheable=true)
    public static List<Club_Table__c> getAvailableTables() {

        return [
            SELECT Id, Name, Table_Type__c, Billing_Type__c,
                   Frame_Rate__c, Hourly_Rate__c,
                   Table_Status__c, Is_Active__c
            FROM Club_Table__c
            WHERE Is_Active__c = true
            AND Table_Status__c = 'Available'
            WITH USER_MODE
            ORDER BY Name ASC
            LIMIT 200
        ];
    }

    /**
     * Retrieve one table.
     */
    @AuraEnabled(cacheable=true)
    public static Club_Table__c getTableById(Id tableId) {

        if (tableId == null) {
            throw new TableException('Table ID is required.');
        }

        List<Club_Table__c> results = [
            SELECT Id, Name, Table_Type__c, Billing_Type__c,
                   Frame_Rate__c, Hourly_Rate__c,
                   Table_Status__c, Is_Active__c
            FROM Club_Table__c
            WHERE Id = :tableId
            WITH USER_MODE
            LIMIT 1
        ];

        if (results.isEmpty()) {
            throw new TableException('Table record was not found.');
        }

        return results[0];
    }

    /**
     * Update table pricing and billing configuration.
     */
    @AuraEnabled
    public static void updateTablePricing(
        Id tableId,
        String billingType,
        Decimal frameRate,
        Decimal hourlyRate
    ) {

        if (tableId == null) {
            throw new TableException('Table ID is required.');
        }

        Club_Table__c changes = new Club_Table__c(
            Id = tableId,
            Billing_Type__c = billingType,
            Frame_Rate__c = frameRate,
            Hourly_Rate__c = hourlyRate
        );

        validateTable(
            new Club_Table__c(
                Name = 'Validation',
                Table_Type__c = 'Snooker',
                Billing_Type__c = billingType,
                Frame_Rate__c = frameRate,
                Hourly_Rate__c = hourlyRate
            )
        );

        try {
            Club_Table__c existing = [
                SELECT Id, Table_Status__c, Is_Active__c
                FROM Club_Table__c
                WHERE Id = :tableId
                WITH USER_MODE
                LIMIT 1
            ];

            if (!existing.Is_Active__c) {
                throw new TableException(
                    'Cannot update pricing for an inactive table.'
                );
            }

            if (existing.Table_Status__c == 'Occupied') {
                throw new TableException(
                    'Cannot change pricing while the table is occupied.'
                );
            }

            Database.update(changes, AccessLevel.USER_MODE);

        } catch (QueryException ex) {
            throw new TableException(
                'Table record was not found or access was denied.'
            );
        } catch (DmlException ex) {
            throw new TableException(
                'Unable to update table pricing: ' + ex.getDmlMessage(0)
            );
        }
    }

    /**
     * Put a table into maintenance or make it available again.
     */
    @AuraEnabled
    public static void setMaintenanceStatus(
        Id tableId,
        Boolean underMaintenance
    ) {

        if (tableId == null || underMaintenance == null) {
            throw new TableException(
                'Table ID and maintenance status are required.'
            );
        }

        try {
            Club_Table__c tableRecord = [
                SELECT Id, Table_Status__c, Is_Active__c
                FROM Club_Table__c
                WHERE Id = :tableId
                WITH USER_MODE
                LIMIT 1
            ];

            if (!tableRecord.Is_Active__c) {
                throw new TableException('Table is inactive.');
            }

            if (tableRecord.Table_Status__c == 'Occupied') {
                throw new TableException(
                    'An occupied table cannot be moved into maintenance.'
                );
            }

            if (underMaintenance) {
                tableRecord.Table_Status__c = 'Maintenance';
            } else if (tableRecord.Table_Status__c == 'Maintenance') {
                tableRecord.Table_Status__c = 'Available';
            }

            Database.update(tableRecord, AccessLevel.USER_MODE);

        } catch (QueryException ex) {
            throw new TableException(
                'Table record was not found or access was denied.'
            );
        } catch (DmlException ex) {
            throw new TableException(
                'Unable to update maintenance status: ' +
                ex.getDmlMessage(0)
            );
        }
    }

    /**
     * Deactivate a table without deleting historical records.
     */
    @AuraEnabled
    public static void deactivateTable(Id tableId) {

        if (tableId == null) {
            throw new TableException('Table ID is required.');
        }

        try {
            Club_Table__c tableRecord = [
                SELECT Id, Is_Active__c, Table_Status__c
                FROM Club_Table__c
                WHERE Id = :tableId
                WITH USER_MODE
                LIMIT 1
            ];

            if (tableRecord.Table_Status__c == 'Occupied') {
                throw new TableException(
                    'Cannot deactivate an occupied table.'
                );
            }

            tableRecord.Is_Active__c = false;

            Database.update(tableRecord, AccessLevel.USER_MODE);

        } catch (QueryException ex) {
            throw new TableException(
                'Table record was not found or access was denied.'
            );
        } catch (DmlException ex) {
            throw new TableException(
                'Unable to deactivate table: ' + ex.getDmlMessage(0)
            );
        }
    }
}