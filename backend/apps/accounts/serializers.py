from django.contrib.auth.password_validation import validate_password
from rest_framework import serializers

from .models import (
    BuildingBlock,
    BuildingFloor,
    ExamHall,
    HallLayout,
    RemovedStudentRecord,
    RemovedUser,
    SeatAllocation,
    SeatAllocationRun,
    CoordinatorPermissionConfig,
    Subject,
    User,
)


class LoginSerializer(serializers.Serializer):
    username = serializers.CharField(max_length=150)
    password = serializers.CharField(min_length=1, max_length=10, write_only=True, trim_whitespace=False)


class MeSerializer(serializers.Serializer):
    username = serializers.CharField()
    role = serializers.CharField()
    full_name = serializers.CharField()


class UserCreateSerializer(serializers.Serializer):
    username = serializers.CharField(max_length=150)
    password = serializers.CharField(min_length=1, max_length=10, write_only=True, trim_whitespace=False)
    role = serializers.ChoiceField(choices=User.Roles.choices)

    def validate_username(self, value):
        normalized = value.strip()
        if User.objects.filter(username__iexact=normalized).exists():
            raise serializers.ValidationError('Username already exists.')
        return normalized

    def validate(self, attrs):
        temp_user = User(username=attrs['username'], role=attrs['role'])
        validate_password(attrs['password'], user=temp_user)
        return attrs


class UserSearchSerializer(serializers.ModelSerializer):
    class Meta:
        model = User
        fields = ('id', 'username', 'role', 'is_active')


class UserUpdateSerializer(serializers.Serializer):
    password = serializers.CharField(min_length=1, max_length=10, required=False, allow_blank=False, trim_whitespace=False)
    role = serializers.ChoiceField(choices=User.Roles.choices, required=False)

    def validate(self, attrs):
        if not attrs:
            raise serializers.ValidationError('At least one field (password or role) is required.')
        user = self.context.get('target_user')
        password = attrs.get('password')
        if password:
            validate_password(password, user=user)
        return attrs


class UserRemoveSerializer(serializers.Serializer):
    confirm_username = serializers.CharField(max_length=150)
    reason = serializers.CharField(max_length=255, required=False, allow_blank=True)


class RemovedUserSerializer(serializers.ModelSerializer):
    removed_by = serializers.SerializerMethodField()

    class Meta:
        model = RemovedUser
        fields = ('id', 'username', 'role', 'removed_at', 'removed_by', 'reason')

    def get_removed_by(self, obj):
        return obj.removed_by.username if obj.removed_by else None


class StudentRemoveSerializer(serializers.Serializer):
    student_id = serializers.CharField(max_length=50)
    confirm_student_id = serializers.CharField(max_length=50)

    def validate(self, attrs):
        if attrs['student_id'].strip() != attrs['confirm_student_id'].strip():
            raise serializers.ValidationError('Confirmation student ID does not match.')
        return attrs


class RemovedStudentRecordSerializer(serializers.ModelSerializer):
    removed_by = serializers.SerializerMethodField()

    class Meta:
        model = RemovedStudentRecord
        fields = (
            'id',
            'student_id',
            'student_name',
            'email',
            'department',
            'semester',
            'subject_code',
            'subject_name',
            'exam_date',
            'exam_session',
            'removed_at',
            'removed_by',
        )

    def get_removed_by(self, obj):
        return obj.removed_by.username if obj.removed_by else None


class SubjectSerializer(serializers.ModelSerializer):
    class Meta:
        model = Subject
        fields = ('id', 'name', 'code', 'department', 'semester')


class SubjectCreateSerializer(serializers.Serializer):
    name = serializers.CharField(max_length=150)
    code = serializers.CharField(max_length=30, required=False, allow_blank=True)
    department = serializers.CharField(max_length=100, required=False, allow_blank=True)
    semester = serializers.CharField(max_length=30, required=False, allow_blank=True)

    def validate(self, attrs):
        name = (attrs.get('name') or '').strip()
        code = (attrs.get('code') or '').strip()
        department = (attrs.get('department') or '').strip()
        semester = (attrs.get('semester') or '').strip()

        if not name:
            raise serializers.ValidationError({'name': 'Subject name is required.'})

        exists = Subject.objects.filter(
            name__iexact=name,
            department__iexact=department,
            semester__iexact=semester,
        ).exists()
        if exists:
            raise serializers.ValidationError('Subject already exists for the selected department and semester.')

        attrs['name'] = name
        attrs['code'] = code
        attrs['department'] = department
        attrs['semester'] = semester
        return attrs


class BlockCreateSerializer(serializers.Serializer):
    name = serializers.CharField(max_length=100)

    def validate_name(self, value):
        name = value.strip()
        if not name:
            raise serializers.ValidationError('Block name is required.')
        if BuildingBlock.objects.filter(name__iexact=name).exists():
            raise serializers.ValidationError('Block already exists.')
        return name


class FloorCreateSerializer(serializers.Serializer):
    block_id = serializers.IntegerField()
    name = serializers.CharField(max_length=100)

    def validate(self, attrs):
        block_id = attrs.get('block_id')
        name = (attrs.get('name') or '').strip()
        if not name:
            raise serializers.ValidationError({'name': 'Floor name is required.'})
        try:
            block = BuildingBlock.objects.get(id=block_id)
        except BuildingBlock.DoesNotExist:
            raise serializers.ValidationError({'block_id': 'Selected block not found.'})
        if BuildingFloor.objects.filter(block=block, name__iexact=name).exists():
            raise serializers.ValidationError('Floor already exists in selected block.')
        attrs['name'] = name
        attrs['block'] = block
        return attrs


class HallCreateSerializer(serializers.Serializer):
    floor_id = serializers.IntegerField()
    name = serializers.CharField(max_length=100)

    def validate(self, attrs):
        floor_id = attrs.get('floor_id')
        name = (attrs.get('name') or '').strip()
        if not name:
            raise serializers.ValidationError({'name': 'Hall name is required.'})
        try:
            floor = BuildingFloor.objects.get(id=floor_id)
        except BuildingFloor.DoesNotExist:
            raise serializers.ValidationError({'floor_id': 'Selected floor not found.'})
        if ExamHall.objects.filter(floor=floor, name__iexact=name).exists():
            raise serializers.ValidationError('Hall already exists in selected floor.')
        attrs['name'] = name
        attrs['floor'] = floor
        return attrs


class HallLayoutSaveSerializer(serializers.Serializer):
    hall_id = serializers.IntegerField()
    rows = serializers.IntegerField(min_value=1, max_value=300)
    columns = serializers.IntegerField(min_value=1, max_value=300)

    def validate_hall_id(self, value):
        if not ExamHall.objects.filter(id=value).exists():
            raise serializers.ValidationError('Selected hall not found.')
        return value


class BlockSerializer(serializers.ModelSerializer):
    class Meta:
        model = BuildingBlock
        fields = ('id', 'name')


class FloorSerializer(serializers.ModelSerializer):
    block_id = serializers.IntegerField(source='block.id', read_only=True)

    class Meta:
        model = BuildingFloor
        fields = ('id', 'name', 'block_id')


class HallSerializer(serializers.ModelSerializer):
    floor_id = serializers.IntegerField(source='floor.id', read_only=True)
    block_id = serializers.IntegerField(source='floor.block.id', read_only=True)

    class Meta:
        model = ExamHall
        fields = ('id', 'name', 'floor_id', 'block_id')


class HallLayoutSerializer(serializers.ModelSerializer):
    hall_id = serializers.IntegerField(source='hall.id', read_only=True)

    class Meta:
        model = HallLayout
        fields = ('hall_id', 'rows', 'columns', 'updated_at')


class SeatAllocationRequestSerializer(serializers.Serializer):
    departments = serializers.ListField(child=serializers.CharField(), required=False, default=list)
    semesters = serializers.ListField(child=serializers.CharField(), required=False, default=list)
    subjects = serializers.ListField(child=serializers.CharField(), required=False, default=list)
    block_ids = serializers.ListField(child=serializers.IntegerField(min_value=1), required=False, default=list)
    floor_ids = serializers.ListField(child=serializers.IntegerField(min_value=1), required=False, default=list)
    hall_ids = serializers.ListField(child=serializers.IntegerField(min_value=1), required=False, default=list)
    exam_date = serializers.DateField()
    exam_session = serializers.ChoiceField(choices=['Morning', 'Afternoon'])
    proceed = serializers.BooleanField(required=False, default=False)

    def validate(self, attrs):
        block_ids = list(dict.fromkeys(attrs.get('block_ids', [])))
        floor_ids = list(dict.fromkeys(attrs.get('floor_ids', [])))
        hall_ids = list(dict.fromkeys(attrs.get('hall_ids', [])))

        blocks = list(BuildingBlock.objects.filter(id__in=block_ids).values_list('id', flat=True))
        missing_blocks = sorted(set(block_ids) - set(blocks))
        if missing_blocks:
            raise serializers.ValidationError({'block_ids': f'Invalid block ids: {missing_blocks}'})

        floors = list(BuildingFloor.objects.filter(id__in=floor_ids).values('id', 'block_id'))
        floor_map = {f['id']: f['block_id'] for f in floors}
        missing_floors = sorted(set(floor_ids) - set(floor_map.keys()))
        if missing_floors:
            raise serializers.ValidationError({'floor_ids': f'Invalid floor ids: {missing_floors}'})
        if block_ids:
            bad_floors = [fid for fid, bid in floor_map.items() if bid not in block_ids]
            if bad_floors:
                raise serializers.ValidationError({'floor_ids': f'Floors not linked to selected blocks: {bad_floors}'})

        halls = list(ExamHall.objects.filter(id__in=hall_ids).values('id', 'floor_id'))
        hall_map = {h['id']: h['floor_id'] for h in halls}
        missing_halls = sorted(set(hall_ids) - set(hall_map.keys()))
        if missing_halls:
            raise serializers.ValidationError({'hall_ids': f'Invalid hall ids: {missing_halls}'})
        if floor_ids:
            bad_halls = [hid for hid, fid in hall_map.items() if fid not in floor_ids]
            if bad_halls:
                raise serializers.ValidationError({'hall_ids': f'Halls not linked to selected floors: {bad_halls}'})

        normalized = lambda values: sorted({str(v).strip() for v in values if str(v).strip() and str(v).strip().lower() != 'none'})
        attrs['departments'] = normalized(attrs.get('departments', []))
        attrs['semesters'] = normalized(attrs.get('semesters', []))
        attrs['subjects'] = normalized(attrs.get('subjects', []))
        attrs['block_ids'] = block_ids
        attrs['floor_ids'] = floor_ids
        attrs['hall_ids'] = hall_ids
        return attrs


class SeatAllocationRemoveSerializer(serializers.Serializer):
    block_id = serializers.IntegerField(min_value=1)
    floor_id = serializers.IntegerField(min_value=1)
    hall_id = serializers.IntegerField(min_value=1)
    exam_date = serializers.DateField()
    exam_session = serializers.ChoiceField(choices=['Morning', 'Afternoon'])

    def validate(self, attrs):
        block_id = attrs['block_id']
        floor_id = attrs['floor_id']
        hall_id = attrs['hall_id']

        block = BuildingBlock.objects.filter(id=block_id).first()
        if block is None:
            raise serializers.ValidationError({'block_id': 'Selected block not found.'})

        floor = BuildingFloor.objects.filter(id=floor_id).first()
        if floor is None:
            raise serializers.ValidationError({'floor_id': 'Selected floor not found.'})
        if floor.block_id != block.id:
            raise serializers.ValidationError({'floor_id': 'Selected floor is not linked to selected block.'})

        hall = ExamHall.objects.filter(id=hall_id).first()
        if hall is None:
            raise serializers.ValidationError({'hall_id': 'Selected hall not found.'})
        if hall.floor_id != floor.id:
            raise serializers.ValidationError({'hall_id': 'Selected hall is not linked to selected floor.'})

        attrs['block'] = block
        attrs['floor'] = floor
        attrs['hall'] = hall
        return attrs


class SeatAllocationSerializer(serializers.ModelSerializer):
    student_id = serializers.CharField(source='student.student_id', read_only=True)
    student_name = serializers.CharField(source='student.student_name', read_only=True)
    hall_name = serializers.CharField(source='hall.name', read_only=True)

    class Meta:
        model = SeatAllocation
        fields = (
            'id',
            'student_id',
            'student_name',
            'subject_code',
            'hall_name',
            'seat_row',
            'seat_column',
            'seat_label',
            'constraint_violation',
        )


class SeatAllocationRunSerializer(serializers.ModelSerializer):
    class Meta:
        model = SeatAllocationRun
        fields = (
            'id',
            'exam_date',
            'exam_session',
            'selected_departments',
            'selected_semesters',
            'selected_subjects',
            'selected_block_ids',
            'selected_floor_ids',
            'selected_hall_ids',
            'total_candidates',
            'total_capacity',
            'allocated_count',
            'unallocated_count',
            'constraint_violations_count',
            'unallocated_student_ids',
            'created_at',
        )


class CoordinatorPermissionConfigSerializer(serializers.ModelSerializer):
    class Meta:
        model = CoordinatorPermissionConfig
        fields = (
            'can_access_students',
            'can_access_subjects',
            'can_access_halls',
            'can_access_seat_allocations',
            'can_access_view_reports',
            'can_access_notifications',
            'updated_at',
        )


class FacultyHallAssignSerializer(serializers.Serializer):
    username = serializers.CharField(max_length=150)
    block_id = serializers.IntegerField(min_value=1)
    floor_id = serializers.IntegerField(min_value=1)
    hall_id = serializers.IntegerField(min_value=1)

    def validate(self, attrs):
        username = (attrs.get('username') or '').strip()
        block_id = attrs.get('block_id')
        floor_id = attrs.get('floor_id')
        hall_id = attrs.get('hall_id')

        if not username:
            raise serializers.ValidationError({'username': 'Username is required.'})

        user = User.objects.filter(username__iexact=username).first()
        if user is None:
            raise serializers.ValidationError({'username': 'User not found.'})
        if user.role != User.Roles.INVIGILATOR:
            raise serializers.ValidationError({'username': 'Only invigilator users can be assigned to a hall.'})

        block = BuildingBlock.objects.filter(id=block_id).first()
        if block is None:
            raise serializers.ValidationError({'block_id': 'Selected block not found.'})

        floor = BuildingFloor.objects.filter(id=floor_id).first()
        if floor is None:
            raise serializers.ValidationError({'floor_id': 'Selected floor not found.'})
        if floor.block_id != block.id:
            raise serializers.ValidationError({'floor_id': 'Selected floor does not belong to selected block.'})

        hall = ExamHall.objects.filter(id=hall_id).first()
        if hall is None:
            raise serializers.ValidationError({'hall_id': 'Selected hall not found.'})
        if hall.floor_id != floor.id:
            raise serializers.ValidationError({'hall_id': 'Selected hall does not belong to selected floor.'})

        active_run = SeatAllocationRun.objects.order_by('-exam_date', '-created_at').first()
        if active_run is not None:
            active_slot_text = f'{active_run.exam_date} ({active_run.exam_session})'
            # If invigilator already mapped to a hall and that hall has allocations in active slot, block reassignment.
            if user.assigned_hall_id is not None:
                is_user_active_slot_assigned = SeatAllocation.objects.filter(
                    hall_id=user.assigned_hall_id,
                    exam_date=active_run.exam_date,
                    exam_session=active_run.exam_session,
                ).exists()
                if is_user_active_slot_assigned:
                    current_hall_name = user.assigned_hall.name if user.assigned_hall else 'Assigned Hall'
                    raise serializers.ValidationError(
                        {
                            'username': (
                                f'Invigilator already assigned for active slot {active_slot_text} '
                                f'in hall "{current_hall_name}". Unassign first to remap.'
                            )
                        }
                    )

            # Prevent multiple invigilators being assigned to same hall for active slot.
            is_target_hall_active = SeatAllocation.objects.filter(
                hall_id=hall.id,
                exam_date=active_run.exam_date,
                exam_session=active_run.exam_session,
            ).exists()
            if is_target_hall_active:
                already_assigned_user = (
                    User.objects.filter(role=User.Roles.INVIGILATOR, assigned_hall_id=hall.id)
                    .exclude(id=user.id)
                    .first()
                )
                if already_assigned_user is not None:
                    raise serializers.ValidationError(
                        {
                            'hall_id': (
                                f'Hall already has assigned invigilator "{already_assigned_user.username}" '
                                f'for active slot {active_slot_text}.'
                            )
                        }
                    )

        attrs['username'] = username
        attrs['target_user'] = user
        attrs['target_hall'] = hall
        return attrs


class FacultyHallUnassignSerializer(serializers.Serializer):
    username = serializers.CharField(max_length=150)

    def validate(self, attrs):
        username = (attrs.get('username') or '').strip()
        if not username:
            raise serializers.ValidationError({'username': 'Username is required.'})

        user = User.objects.filter(username__iexact=username).first()
        if user is None:
            raise serializers.ValidationError({'username': 'User not found.'})
        if user.role != User.Roles.INVIGILATOR:
            raise serializers.ValidationError({'username': 'Only invigilator users can be unassigned.'})
        if user.assigned_hall_id is None:
            raise serializers.ValidationError({'username': 'This user has no assigned hall.'})

        attrs['username'] = username
        attrs['target_user'] = user
        return attrs


class NotificationDispatchSerializer(serializers.Serializer):
    message = serializers.CharField(required=False, allow_blank=True, max_length=1200)
    send_email = serializers.BooleanField(required=False, default=True)
    send_seat_update = serializers.BooleanField(required=False, default=False)

    def validate(self, attrs):
        send_email = attrs.get('send_email', True)
        send_seat_update = attrs.get('send_seat_update', False)
        message = (attrs.get('message') or '').strip()

        if not send_email and not send_seat_update:
            raise serializers.ValidationError('Select at least one delivery channel.')
        if not message and not send_seat_update:
            raise serializers.ValidationError({'message': 'Message is required unless seat update template is selected.'})
        attrs['message'] = message
        return attrs
