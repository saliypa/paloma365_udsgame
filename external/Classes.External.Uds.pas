unit Classes.External.Uds;

interface

uses
     System.JSON, System.Classes,
     System.Generics.Collections, System.IOUtils,
    {$IF DEFINED(win32) or DEFINED(win64)}
     WinApi.Windows,
    {$ENDIF}
     System.SysUtils;

{$REGION 'UdsTypes'}
type
     // Front contract: [0] = 'OK' | 'Errors', [1] = amount to pay | error text.
     TUdsResultStrings = Array of WideString;

type TUdsResult = record
      Status        : string;   // 'OK' | 'Errors'
      StatusMessage : string;   // amount to pay, or error message
end;

// UDS credentials are entered and stored by the plugin itself
// (UDS_Game_SetLoginData -> registry HKCU\Software\Paloma365\API UDSGame).
// Kept for symmetry with other integrations / possible future use.
type TUdsLoginData = record
      CompanyId     : string;
      ApiKey        : string;
      BaseUrl       : string;
end;

const
     UdsStatusOK    = 'OK';
     UdsStatusError = 'Errors';

var  LoginDataTemp : TUdsLoginData;
{$ENDREGION 'UdsTypes'}

{$REGION 'UdsLib'}
type
  // MyPlugin - plugin init (captures Application.Handle)
  TExtUdsPlugin       = procedure (AppHandle: THandle); StdCall;

type
  // UDS_Game_SetLoginData - settings window (company id, api key)
  TExtUdsSetLoginData = function (AppHandle: THandle):boolean; StdCall;

type
  // Loyalty_IntMain - run a receipt operation.
  // Result[0] = 'OK' | 'Errors', Result[1] = amount to pay | error text.
  TLoyalty_IntMain    = function (AppHandle: THandle; Amount:string; EmployId: string=''):TUdsResultStrings; StdCall;


var
  LibHandleUds: THandle;
  //function
  ExtUdsPlugin: TExtUdsPlugin;
  ExtUdsSetLoginData: TExtUdsSetLoginData;
  Loyalty_IntMain: TLoyalty_IntMain;

  function PlugLib_Uds(PathName:string):boolean;
  function UnPlugLib_Uds:boolean;

const
    DLLPathUds              = 'UDS_Game.dll';
    resExtUdsPlugin         = 'MyPlugin';
    resExtUdsSetLoginData   = 'UDS_Game_SetLoginData';
    resExtFrontIntMain      = 'Loyalty_IntMain';

{$ENDREGION 'UdsLib'}

implementation


{$REGION 'UdsLib'}
function PlugLib_Uds(PathName:string):boolean;
begin
 Result:=False;
 try
  if Assigned(ExtUdsPlugin)       and
     Assigned(ExtUdsSetLoginData) and
     Assigned(Loyalty_IntMain)    then
   begin
    Result:=True;
    exit;
   end;

  @ExtUdsPlugin       := nil;
  @ExtUdsSetLoginData := nil;
  @Loyalty_IntMain    := nil;
  LibHandleUds := LoadLibrary(PChar(PathName));
  if LibHandleUds >= 32 then
    begin
     @ExtUdsPlugin       := GetProcAddress(LibHandleUds,PWideChar(resExtUdsPlugin));
     @ExtUdsSetLoginData := GetProcAddress(LibHandleUds,PWideChar(resExtUdsSetLoginData));
     @Loyalty_IntMain    := GetProcAddress(LibHandleUds,PWideChar(resExtFrontIntMain));
     if Assigned(ExtUdsPlugin)       and
        Assigned(ExtUdsSetLoginData) and
        Assigned(Loyalty_IntMain)    then Result:=True;
    end;
 except on E:Exception do
  //addlog('Has error in "'+DLLPathUds+'"...'+#13#10+e.Message);
 end;
end;

function UnPlugLib_Uds:boolean;
begin
 Result:=False;
 try
  if LibHandleUds >= 32 then
   begin
    if Assigned(ExtUdsPlugin)       then @ExtUdsPlugin := nil;
    if Assigned(ExtUdsSetLoginData) then @ExtUdsSetLoginData := nil;
    if Assigned(Loyalty_IntMain)    then @Loyalty_IntMain := nil;
    FreeLibrary(LibHandleUds);
   end;

  Result:=True;
 except on E:Exception do
  //addlog('Has error in "'+DLLPathUds+'"...'+#13#10+e.Message);
 end;
end;
{$ENDREGION 'UdsLib'}


end.
