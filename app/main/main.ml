(* Entry point of your own executable, which links Ocsigen Server as a
   library and runs the application without a configuration file: the other
   settings are in Project_name_static_config. It is not used when the
   ocsigenserver command loads the application from project_name.conf. *)

(* Where the application runs is given by the environment:
   - [PORT]: the port to listen on, 8080 by default.
   - [ADDRESS]: the IP address to listen on, all the IPv4 ones by default. Behind
     a reverse proxy on the same machine, use [127.0.0.1].
   - [PUBLIC_URL]: the address of the application for its users, such as
     [https://example.org/app]. Set it in production: the absolute links, as
     the activation links sent by email, then use it, rather than the Host
     header of the request, which a client can forge, and the debug mode is
     off. If it has a path, the application is served under this path: a
     reverse proxy must not remove it.
   If one of them is empty, it has its default value. The variables of the
   database are in Project_name_static_config. *)
let getenv name ~default parse =
  match Sys.getenv_opt name with
  | None | Some "" -> default
  | Some s -> (
    match parse s with
    | Some v -> v
    | None ->
        prerr_endline (name ^ ": invalid value: " ^ s);
        exit 2
  )

let port =
  getenv "PORT" ~default:8080 (fun s ->
      match int_of_string_opt s with
      | Some p when p > 0 && p < 65536 -> Some p
      | _ -> None
  )

let address =
  getenv "ADDRESS" ~default:`All (fun s ->
      match Unix.inet_addr_of_string s with
      | a -> Some (if String.contains s ':' then `IPv6 a else `IPv4 a)
      | exception Failure _ -> None
  )

let public_url =
  getenv "PUBLIC_URL" ~default:None (fun s ->
      let url = Uri.of_string s in
      match Uri.scheme url, Uri.host url with
      | Some ("http" | "https"), Some host when host <> "" -> Some (Some url)
      | _ -> None
  )

let application =
  [Staticmod.run ~dir:"local/var/www/project_name" (); Eliom.App.run ()]

let public_host url =
  let port default = Option.value (Uri.port url) ~default in
  let path =
    String.split_on_char '/' (Uri.path url)
    |> List.filter (( <> ) "")
    |> List.map Uri.pct_decode
  in
  Ocsigen.Server.host ?default_hostname:(Uri.host url)
    ~default_httpport:(port 80) ~default_httpsport:(port 443)
    ~default_protocol_is_https:(Uri.scheme url = Some "https")
    (if path = [] then application else [Ocsigen.Server.site path application])

let () =
  Ocsigen.Server.start
    ~ports:[address, port]
    ~usedefaulthostname:(Option.is_some public_url)
    [ ( match public_url with
      | None -> Ocsigen.Server.host application
      | Some url -> public_host url
      )
    ]
