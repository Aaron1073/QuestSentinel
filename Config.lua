local AddOnName, AddOnTable = ...

local function __getBagFamily( bagID )
     if ( bagID == 0 ) then return 0; end
     if ( C_Container and C_Container.GetContainerNumFreeSlots ) then
          local _, family = C_Container.GetContainerNumFreeSlots( bagID );
          return family or 0;
     elseif ( GetContainerNumFreeSlots ) then
          local _, family = GetContainerNumFreeSlots( bagID );
          return family or 0;
     end
     return 0;
end

local function __getBagName( bagID )
     if ( bagID == 0 ) then return "Backpack"; end
     if ( C_Container and C_Container.GetBagName ) then
          return C_Container.GetBagName( bagID ) or ( "Bag %d" ):format( bagID );
     elseif ( GetBagName ) then
          return GetBagName( bagID ) or ( "Bag %d" ):format( bagID );
     end
     return ( "Bag %d" ):format( bagID );
end

function Satchel_GetInventoryBagIDs()
     local ids = { 0 };
     local numBags = NUM_BAG_SLOTS or 4;
     for bagID = 1, numBags do
          table.insert( ids, bagID );
     end
     local reagentBagID = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag;
     if ( reagentBagID and reagentBagID > numBags ) then
          table.insert( ids, reagentBagID );
     end
     return ids;
end

function Satchel_BuildDefaultViews()
     local allBags = {};
     for _, bagID in ipairs( Satchel_GetInventoryBagIDs() ) do
          local slots = 0;
          if ( C_Container and C_Container.GetContainerNumSlots ) then
               slots = C_Container.GetContainerNumSlots( bagID ) or 0;
          elseif ( GetContainerNumSlots ) then
               slots = GetContainerNumSlots( bagID ) or 0;
          end
          if ( slots > 0 ) then table.insert( allBags, bagID ); end
     end
     local views = {};
     if ( #allBags > 0 ) then
          table.insert( views, { key = "0", name = "Backpack", cols = 10, scale = 100, locked = true, independent = false, bags = allBags } );
     end
     return views;
end

local function __initSatchelDB()
     if ( type( SatchelDB ) ~= "table" ) then
          Satchel_PrintUtils( { "com", "bug", "Config.Defaults", "Building SatchelDB!!!!!" } );
          SatchelDB = {
               State = true,
               Banner = true,
               Users = {},
               Sets = {
                    Set1 = {
                         name = "All-in-One",
                         openWithAll = true,
                         views = Satchel_BuildDefaultViews(),
                    },
               },
               Bug = {
                    Messages = {},
                    State = true,
                    Crumb = {},
               },
          };
     end
     SatchelDB.Version = ( C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata( AddOnName, "Version" ) )
          or ( GetAddOnMetadata and GetAddOnMetadata( AddOnName, "Version" ) )
          or "unknown";

     local user, faction, realm, level, class, key = Satchel_ConfigUtils( { "getUserInfo" } );
     if ( not SatchelDB.Users[ key ] ) then
          Satchel_PrintUtils( { "com", "bug", "Config.Defaults", ( "Creating user entry for %s" ):format( key ) } );
          SatchelDB.Users[ key ] = {
               key = key,
               realm = realm,
               faction = faction,
               level = level,
               class = class,
               Active = "Set1",
               Pos = {},
          };
     end
end

local function __initSatchelCDB()
     if ( type( SatchelCDB ) ~= "table" ) then
          Satchel_PrintUtils( { "com", "bug", "Config.Defaults", "Building SatchelCharDB!!!!!" } );
          SatchelCDB = {
               User = {
                    Config = {
                         newItems = true,
                         qsItems = true,
                         qItem = true,
                         snap = true,
                         iIntensity = 0.5,
                         cols = 10,
                         scale = 100,
                    },
               },
               Content = {
                    inSetL = 10,
                    inSetR = 10,
                    inSetT = 60,
                    inSetB = 30,
               },
          };
     end
     if ( type( SatchelCDB.User ) ~= "table" ) then
          SatchelCDB.User = {};
     end
     if ( type( SatchelCDB.User.Config ) ~= "table" ) then
          SatchelCDB.User.Config = {
               newItems = true,
               qsItems = true,
               qItem = true,
               snap = true,
               iIntensity = 0.5,
               cols = 10,
               scale = 100,
          };
     end
     SatchelCDB.User.Config.cols = math.max( 4, math.min( 20, tonumber( SatchelCDB.User.Config.cols ) or 10 ) );
     if ( type( SatchelCDB.Content ) ~= "table" ) then
          SatchelCDB.Content = {
               inSetL = 10,
               inSetR = 10,
               inSetT = 60,
               inSetB = 30,
          };
     end
     if ( SatchelCDB.Content.inSetT == 32 ) then
          SatchelCDB.Content.inSetT = 60;
     end
     if ( SatchelCDB.Content.inSetB == 10 ) then
          SatchelCDB.Content.inSetB = 30;
     end
end

local DEFAULTS_ROUTES = {
     SatchelDB = __initSatchelDB,
     SatchelCDB = __initSatchelCDB,
     init = function()
          Satchel_CoreUtils( { "initialize" } );
     end,
};

function Satchel_Defaults( c )
     assert( type( c ) == "table", "Satchel_Defaults: table required!" );
     local target = unpack( c );
     local handler = DEFAULTS_ROUTES[ target ];
     assert( type( handler ) == "function", ( "Satchel_Defaults: unknown route '%s'" ):format( tostring( target ) ) );
     return handler( c );
end

local CONFIG_ROUTES = {
     setActive = function( c )
          local _, userKey, setKey = unpack( c );
          assert( userKey and SatchelDB.Users[ userKey ], ( "Config.setActive: unknown user '%s'" ):format( tostring( userKey ) ) );
          SatchelDB.Users[ userKey ].key = userKey;
          SatchelDB.Users[ userKey ].Active = setKey;
          Satchel_PrintUtils( { "com", "bug", "Config.ConfigUtils", ( "Active set for %s = %s" ):format( userKey, tostring( setKey ) ) } );
     end,
     getActive = function( c )
          local _, userKey = unpack( c );
          assert( userKey and SatchelDB.Users[ userKey ], ( "Config.getActive: unknown user '%s'" ):format( tostring( userKey ) ) );
          return SatchelDB.Users[ userKey ].key, SatchelDB.Users[ userKey ].Active;
     end,
     getUserInfo = function()
          local toon = UnitName( "player" ) or "Unknown";
          local faction = UnitFactionGroup( "player" ) or "Neutral";
          local realm = GetRealmName() or GetNormalizedRealmName() or "Unknown";
          local level = UnitLevel( "player" ) or 1;
          local class = UnitClass( "player" ) or "Unknown";
          local key = ( "%s-%s" ):format( toon, realm );
          return toon, faction, realm, level, class, key;
     end,
};

function Satchel_ConfigUtils( c )
     assert( type( c ) == "table", "Satchel_ConfigUtils: table required!" );
     local intent = unpack( c );
     local handler = CONFIG_ROUTES[ intent ];
     assert( type( handler ) == "function", ( "Satchel_ConfigUtils: unknown route '%s'" ):format( tostring( intent ) ) );
     return handler( c );
end
