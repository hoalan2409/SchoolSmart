create sequence change_seq;

create function bump_version() returns trigger language plpgsql as $$
begin
    perform pg_advisory_xact_lock(7264001);
    new.version := nextval('change_seq');
    new.updated_at := now();
    return new;
end
$$;

create table users (
    id uuid primary key default uuidv7(),
    username text not null check (username ~ '^[a-z0-9._-]{3,50}$'),
    full_name text not null check (length(full_name) between 1 and 200),
    password_hash text not null,
    role text not null check (role in ('admin', 'teacher')),
    is_active boolean not null default true,
    created_at timestamptz not null default now(),
    constraint users_username_key unique (username)
);

create table refresh_tokens (
    token_hash bytea primary key,
    family_id uuid not null,
    user_id uuid not null references users (id) on delete cascade,
    expires_at timestamptz not null,
    used_at timestamptz,
    revoked_at timestamptz
);
create index refresh_tokens_family_idx on refresh_tokens (family_id);
create index refresh_tokens_user_idx on refresh_tokens (user_id);

create table classes (
    id uuid primary key default uuidv7(),
    name text not null check (length(name) between 1 and 50),
    is_active boolean not null default true,
    last_student_number integer not null default 0,
    version bigint not null default 0,
    updated_at timestamptz not null default now(),
    constraint classes_name_key unique (name)
);
create index classes_version_idx on classes (version);

create table class_teachers (
    class_id uuid not null references classes (id) on delete cascade,
    user_id uuid not null references users (id) on delete cascade,
    primary key (class_id, user_id)
);
create index class_teachers_user_idx on class_teachers (user_id);

create table students (
    id uuid primary key default uuidv7(),
    code text not null,
    full_name text not null check (length(full_name) between 1 and 200),
    class_id uuid not null references classes (id),
    date_of_birth date,
    email text,
    phone text,
    address text,
    parent_name text,
    parent_phone text,
    parent_email text,
    consent_guardian text,
    consent_at timestamptz,
    consent_recorded_by uuid references users (id),
    deleted_at timestamptz,
    created_at timestamptz not null default now(),
    version bigint not null default 0,
    updated_at timestamptz not null default now(),
    constraint students_code_key unique (code),
    check ((consent_at is null) = (consent_guardian is null))
);
create index students_class_idx on students (class_id) where deleted_at is null;
create index students_version_idx on students (version);

create table student_departures (
    student_id uuid not null references students (id) on delete cascade,
    class_id uuid not null references classes (id) on delete cascade,
    version bigint not null default 0,
    updated_at timestamptz not null default now(),
    primary key (student_id, class_id)
);
create index student_departures_version_idx on student_departures (version);

create table face_templates (
    id uuid primary key default uuidv7(),
    student_id uuid not null references students (id) on delete cascade,
    model text not null,
    sealed_embedding bytea,
    created_at timestamptz not null default now(),
    version bigint not null default 0,
    updated_at timestamptz not null default now()
);
create index face_templates_student_idx on face_templates (student_id);
create index face_templates_version_idx on face_templates (version);

create table attendance (
    student_id uuid not null references students (id) on delete cascade,
    date date not null,
    class_id uuid not null references classes (id),
    status text not null check (status in ('present', 'late', 'absent', 'excused')),
    method text not null check (method in ('face', 'manual')),
    similarity real check (similarity between -1 and 1),
    captured_at timestamptz not null,
    recorded_by uuid not null references users (id),
    device_id text not null check (length(device_id) between 1 and 100),
    version bigint not null default 0,
    updated_at timestamptz not null default now(),
    primary key (student_id, date)
);
create index attendance_class_date_idx on attendance (class_id, date);
create index attendance_version_idx on attendance (version);

create table audit_log (
    id bigint generated always as identity primary key,
    at timestamptz not null default now(),
    actor_id uuid references users (id),
    action text not null,
    entity_id uuid not null
);
create index audit_log_entity_idx on audit_log (entity_id);

create trigger classes_version before insert or update on classes
    for each row execute function bump_version();
create trigger students_version before insert or update on students
    for each row execute function bump_version();
create trigger student_departures_version before insert or update on student_departures
    for each row execute function bump_version();
create trigger face_templates_version before insert or update on face_templates
    for each row execute function bump_version();
create trigger attendance_version before insert or update on attendance
    for each row execute function bump_version();

create function record_departure() returns trigger language plpgsql as $$
begin
    insert into student_departures (student_id, class_id)
    values (old.id, old.class_id)
    on conflict (student_id, class_id) do update set updated_at = now();
    return null;
end
$$;

create trigger students_departure after update of class_id on students
    for each row when (old.class_id is distinct from new.class_id)
    execute function record_departure();
